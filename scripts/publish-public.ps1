<#
.SYNOPSIS
    Publica una instantanea limpia (sin historial privado ni work/local) hacia el repositorio espejo publico.
.PARAMETER RemoteUrl
    URL del repositorio destino (por defecto lee publicRemoteUrl de .ai-config.local.json).
.PARAMETER Message
    Mensaje del commit de publicacion en el repo destino.
.PARAMETER DryRun
    Prepara la instantanea limpia y ejecuta check-leaks.py sin hacer push.
#>
[CmdletBinding()]
param(
    [string]$RemoteUrl = '',
    [string]$Message = "chore(release): public snapshot $(Get-Date -Format 'yyyy-MM-dd HH:mm')",
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$repoRoot = Split-Path -Parent $PSScriptRoot
$cfgPath = Join-Path $repoRoot '.ai-config.local.json'
$excludePaths = @('work/', 'local/', '.ai-config.local.json', 'README.public.md')
$publicGitName = ''
$publicGitEmail = ''

if (Test-Path $cfgPath) {
    try {
        $cfg = [System.IO.File]::ReadAllText($cfgPath, $utf8NoBom) | ConvertFrom-Json
        if ([string]::IsNullOrWhiteSpace($RemoteUrl)) {
            $pUrl = $cfg.PSObject.Properties['publicRemoteUrl']
            if ($null -ne $pUrl -and -not [string]::IsNullOrWhiteSpace([string]$pUrl.Value)) {
                $RemoteUrl = [string]$pUrl.Value
            }
        }
        $pName = $cfg.PSObject.Properties['publicGitName']
        if ($null -ne $pName -and -not [string]::IsNullOrWhiteSpace([string]$pName.Value)) {
            $publicGitName = [string]$pName.Value
        }
        $pEmail = $cfg.PSObject.Properties['publicGitEmail']
        if ($null -ne $pEmail -and -not [string]::IsNullOrWhiteSpace([string]$pEmail.Value)) {
            $publicGitEmail = [string]$pEmail.Value
        }
        $pExcl = $cfg.PSObject.Properties['publicExcludePaths']
        if ($null -ne $pExcl -and $null -ne $pExcl.Value) {
            foreach ($ex in @($pExcl.Value)) {
                if ($ex) { $excludePaths += [string]$ex }
            }
        }
    } catch {
        Write-Warning "No se pudo leer .ai-config.local.json: $_"
    }
}

if ([string]::IsNullOrWhiteSpace($publicGitName) -or [string]::IsNullOrWhiteSpace($publicGitEmail)) {
    if (Get-Command gh -ErrorAction SilentlyContinue) {
        try {
            $ghJson = & gh api user 2>$null | Out-String
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($ghJson)) {
                $ghUser = $ghJson | ConvertFrom-Json
                if ([string]::IsNullOrWhiteSpace($publicGitName)) { $publicGitName = [string]$ghUser.login }
                if ([string]::IsNullOrWhiteSpace($publicGitEmail)) {
                    $publicGitEmail = "$($ghUser.id)+$($ghUser.login)@users.noreply.github.com"
                }
            }
        } catch {}
    }
}
if ([string]::IsNullOrWhiteSpace($publicGitName)) { $publicGitName = 'PortfoliosLaro' }
if ([string]::IsNullOrWhiteSpace($publicGitEmail)) { $publicGitEmail = 'PortfoliosLaro@users.noreply.github.com' }

if ([string]::IsNullOrWhiteSpace($RemoteUrl)) {
    $RemoteUrl = 'https://github.com/PortfoliosLaro/ai-config-public.git'
}

# 1. Validacion anti-fugas previa
$leakScript = Join-Path $repoRoot 'scripts\check-leaks.py'
if (Test-Path $leakScript) {
    Write-Host "[Publish] Ejecutando check-leaks.py..." -ForegroundColor Cyan
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    if (Get-Command uv -ErrorAction SilentlyContinue) {
        & uv run python $leakScript
    } elseif (Get-Command python -ErrorAction SilentlyContinue) {
        & python $leakScript
    }
    $leakCode = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($leakCode -ne 0) {
        throw "check-leaks.py detecto fugas; publicacion abortada."
    }
}

# 2. Preparar directorio temporal limpio
$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("ai-config-pub-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

try {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $clonedExisting = $false
    if (-not $DryRun) {
        & git clone --depth 1 --branch main $RemoteUrl $tmpDir 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $clonedExisting = $true
        } else {
            Get-ChildItem -Path $tmpDir -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            & git -C $tmpDir init -b main | Out-Null
            & git -C $tmpDir remote add origin $RemoteUrl | Out-Null
        }
    } else {
        & git -C $tmpDir init -b main | Out-Null
    }
    $ErrorActionPreference = $prev

    # Limpiar arbol de trabajo destino manteniendo .git
    Get-ChildItem -Path $tmpDir -Force | Where-Object { $_.Name -ne '.git' } | Remove-Item -Recurse -Force

    # Copiar solo archivos rastreados de HEAD (sin historial privado)
    $tracked = & git -C $repoRoot ls-files
    $copiedCount = 0
    foreach ($rel in $tracked) {
        $norm = ($rel -replace '\\', '/').Trim()
        if ([string]::IsNullOrWhiteSpace($norm)) { continue }
        $skip = $false
        foreach ($ex in $excludePaths) {
            $exNorm = ($ex -replace '\\', '/').TrimStart('./')
            if ($exNorm.EndsWith('/')) {
                if ($norm.StartsWith($exNorm)) { $skip = $true; break }
            } elseif ($norm -eq $exNorm -or $norm.StartsWith("$exNorm/")) {
                $skip = $true; break
            }
        }
        if ($skip) { continue }

        $srcFile = Join-Path $repoRoot ($norm -replace '/', '\')
        if (-not (Test-Path $srcFile)) { continue }
        $destFile = Join-Path $tmpDir ($norm -replace '/', '\')
        $destParent = Split-Path -Parent $destFile
        if ($destParent -and -not (Test-Path $destParent)) {
            New-Item -ItemType Directory -Path $destParent -Force | Out-Null
        }
        Copy-Item -Path $srcFile -Destination $destFile -Force
        $copiedCount++
    }

    $publicReadme = Join-Path $repoRoot 'README.public.md'
    if (Test-Path $publicReadme) {
        Copy-Item -Path $publicReadme -Destination (Join-Path $tmpDir 'README.md') -Force
    }

    Write-Host "[Publish] Instantanea limpia preparada ($copiedCount archivos) -> $RemoteUrl" -ForegroundColor Cyan

    if ($DryRun) {
        Write-Host "[DryRun] Sin push al remoto. Historial en snapshot: 0 commits privados." -ForegroundColor Magenta
        return
    }

    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & git -C $tmpDir config --local user.name $publicGitName
    & git -C $tmpDir config --local user.email $publicGitEmail
    & git -C $tmpDir add -A
    $dirty = (& git -C $tmpDir status --porcelain | Out-String).Trim()
    if ([string]::IsNullOrWhiteSpace($dirty)) {
        Write-Host "[OK] El repo publico ya esta al dia sin cambios pendientes." -ForegroundColor Green
        return
    }

    & git -C $tmpDir commit -m $Message
    if ($LASTEXITCODE -ne 0) { throw "Error en git commit sobre instantanea publica." }

    if ($clonedExisting) {
        & git -C $tmpDir push origin main
    } else {
        & git -C $tmpDir push -u origin main
    }
    if ($LASTEXITCODE -ne 0) { throw "Error en git push hacia $RemoteUrl. Verifica que el repo exista en GitHub y tengas permisos." }
    $ErrorActionPreference = $prev

    Write-Host "[OK] Instantanea limpia publicada en $RemoteUrl" -ForegroundColor Green
} finally {
    if (Test-Path $tmpDir) {
        Remove-Item -Path $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

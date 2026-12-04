<#
.SYNOPSIS
    Sincroniza la capa personal local/ (memoria y overrides personales) con su repositorio Git privado aparte.
#>
[CmdletBinding()]
param(
    [string]$Message = "chore(memory): sync $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$localRoot = Join-Path $repoRoot 'local'
$cfgPath = Join-Path $repoRoot '.ai-config.local.json'

if (-not (Test-Path $cfgPath)) {
    Write-Host "[SKIP] No existe .ai-config.local.json; sin remoto privado para local/." -ForegroundColor Yellow
    return
}

$cfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
$prop = $cfg.PSObject.Properties['localRemoteUrl']
$remoteUrl = if ($null -ne $prop) { [string]$prop.Value } else { '' }

if ([string]::IsNullOrWhiteSpace($remoteUrl)) {
    Write-Host "[SKIP] localRemoteUrl no configurado en .ai-config.local.json." -ForegroundColor Yellow
    return
}

if (-not (Test-Path $localRoot)) {
    New-Item -ItemType Directory -Path (Join-Path $localRoot 'knowledge') -Force | Out-Null
}

$prev = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try {
    if (-not (Test-Path (Join-Path $localRoot '.git'))) {
        Write-Host "[Memory] Inicializando repo Git independiente en local/..." -ForegroundColor Cyan
        & git -C $localRoot init | Out-Null
        & git -C $localRoot remote add origin $remoteUrl
    } else {
        $existingRemote = (& git -C $localRoot remote get-url origin 2>$null | Out-String).Trim()
        if ($existingRemote -ne $remoteUrl) {
            if ([string]::IsNullOrWhiteSpace($existingRemote)) {
                & git -C $localRoot remote add origin $remoteUrl
            } else {
                & git -C $localRoot remote set-url origin $remoteUrl
            }
        }
    }

    $upstream = (& git -C $localRoot rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($upstream)) {
        & git -C $localRoot pull --rebase --autostash
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "[Memory] Fallo git pull --rebase en local/; revisa conflictos."
            return
        }
    }

    $dirty = (& git -C $localRoot status --porcelain | Out-String).Trim()
    if (-not [string]::IsNullOrWhiteSpace($dirty)) {
        & git -C $localRoot add -A
        & git -C $localRoot commit -m $Message
        if ($LASTEXITCODE -eq 0) {
            if ([string]::IsNullOrWhiteSpace($upstream)) {
                & git -C $localRoot push -u origin HEAD
            } else {
                & git -C $localRoot push
            }
        }
    } else {
        Write-Host "[OK] Memoria local/ al dia." -ForegroundColor Green
    }
} finally {
    $ErrorActionPreference = $prev
}

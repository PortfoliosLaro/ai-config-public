<#
.SYNOPSIS
    Instala y actualiza de forma idempotente los plugins externos declarados en manifests/plugins.json.
.DESCRIPTION
    Gestiona los plugins de marketplace para Gemini Antigravity (CLI 'agy') y GitHub Copilot (CLI 'copilot').
    Si un CLI no esta disponible en PATH, se omite limpiamente con [SKIP].
.PARAMETER InstallOnly
    Solo instala los plugins y marketplaces faltantes sin actualizar los ya instalados (usado por setup.ps1 -InstallPlugins).
.PARAMETER DryRun
    Muestra los comandos que se ejecutarian sin realizar cambios.
#>
[CmdletBinding()]
param(
    [switch]$InstallOnly,
    [switch]$DryRun,
    [switch]$NoWork
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Evita ejecuciones concurrentes entre la tarea semanal y llamadas manuales
$mutex = [System.Threading.Mutex]::new($false, 'Local\AIConfigPluginsLock')
$lockAcquired = $false
try {
    $lockAcquired = $mutex.WaitOne(15000)
} catch [System.Threading.AbandonedMutexException] {
    $lockAcquired = $true
}
if (-not $lockAcquired) {
    Write-Warning "Otra actualizacion de plugins de ai-config esta en curso; se omite esta ejecucion."
    return
}

try {
    $repoRoot = $PSScriptRoot
    $manifestPath = Join-Path $repoRoot 'manifests\plugins.json'
    $manifestPaths = [System.Collections.Generic.List[string]]::new()
    if (Test-Path $manifestPath) {
        $manifestPaths.Add($manifestPath)
    } else {
        Write-Warning "[Plugins] No se encontro $manifestPath."
    }
    $workManifestPath = Join-Path $repoRoot 'work\manifests\plugins.json'
    if (-not $NoWork -and (Test-Path $workManifestPath)) {
        $manifestPaths.Add($workManifestPath)
    }

    function Get-JsonProp {
        param($Obj, [string]$Name, $Default = @())
        if ($null -eq $Obj) { return $Default }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -eq $p -or $null -eq $p.Value) { return $Default }
        return $p.Value
    }

    $geminiTargets = [System.Collections.Generic.List[string]]::new()
    $copilotMarketplaces = [System.Collections.Generic.List[string]]::new()
    $copilotTargets = [System.Collections.Generic.List[string]]::new()

    foreach ($mpFile in $manifestPaths) {
        try {
            $m = Get-Content $mpFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($g in @(Get-JsonProp -Obj $m -Name 'gemini_marketplace_plugins')) {
                if ($g -and -not $geminiTargets.Contains([string]$g)) { $geminiTargets.Add([string]$g) }
            }
            foreach ($cm in @(Get-JsonProp -Obj $m -Name 'copilot_marketplaces')) {
                if ($cm -and -not $copilotMarketplaces.Contains([string]$cm)) { $copilotMarketplaces.Add([string]$cm) }
            }
            $cp = Get-JsonProp -Obj $m -Name 'copilot_plugins' -Default $null
            if ($cp) {
                foreach ($p in @(Get-JsonProp -Obj $cp -Name 'awesome_copilot')) { $copilotTargets.Add("$p@awesome-copilot") }
                foreach ($p in @(Get-JsonProp -Obj $cp -Name 'superpowers_marketplace')) { $copilotTargets.Add("$p@superpowers-marketplace") }
                foreach ($p in @(Get-JsonProp -Obj $cp -Name 'direct')) { $copilotTargets.Add([string]$p) }
            }
            foreach ($p in @(Get-JsonProp -Obj $m -Name 'copilot_ui_plugins_optional')) { $copilotTargets.Add("$p@awesome-copilot") }
        } catch {
            Write-Warning "[Plugins] No se pudo leer ${mpFile}: $_"
        }
    }

    function Test-CliReady {
        param(
            [string]$Name,
            [string[]]$ProbeArgs = @('--version')
        )
        if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) { return $false }
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $Name @ProbeArgs *> $null
            return ($LASTEXITCODE -eq 0)
        } catch {
            return $false
        } finally {
            $ErrorActionPreference = $prev
        }
    }

    function Invoke-NativeCapture {
        param(
            [string]$Name,
            [string[]]$CommandArgs
        )
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $out = & $Name @CommandArgs 2>$null
            return ($out -join "`n")
        } finally {
            $ErrorActionPreference = $prev
        }
    }

    # --- 1. Gemini Antigravity (agy) ---
    if (Test-CliReady -Name 'agy') {
        Write-Host "[Plugins][agy] Comprobando plugins de Antigravity..." -ForegroundColor Cyan
        $installedAgy = @()
        try {
            $agyJson = Invoke-NativeCapture -Name 'agy' -CommandArgs @('plugin', 'list', '--json')
            if ($agyJson) {
                $installedAgy = @((ConvertFrom-Json $agyJson) | ForEach-Object { $_.name })
            }
        } catch {}

        foreach ($target in $geminiTargets) {
            $pluginName = ($target -split '@')[0]
            if ($installedAgy -contains $pluginName) { continue }
            if ($DryRun) {
                Write-Host "[DryRun][agy] Instalaria: agy plugin install $target" -ForegroundColor DarkCyan
                continue
            }
            Write-Host "[Plugins][agy] Instalando $target..." -ForegroundColor Cyan
            $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            & agy plugin install $target
            $code = $LASTEXITCODE
            $ErrorActionPreference = $prev
            if ($code -ne 0) {
                Write-Warning "[Plugins][agy] Error instalando $target (codigo $code)."
            }
        }

        if (-not $InstallOnly) {
            if ($DryRun) {
                Write-Host "[DryRun][agy] Ejecutaria: agy plugin update" -ForegroundColor DarkCyan
            } else {
                Write-Host "[Plugins][agy] Actualizando plugins instalados..." -ForegroundColor Cyan
                $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                & agy plugin update
                $code = $LASTEXITCODE
                $ErrorActionPreference = $prev
                if ($code -ne 0) {
                    Write-Warning "[Plugins][agy] Error actualizando plugins (codigo $code)."
                }
            }
        }
        Write-Host "[OK] Plugins de Antigravity verificados." -ForegroundColor Green
    } else {
        Write-Host "[SKIP] CLI 'agy' no disponible; se omite gestion de plugins de Antigravity." -ForegroundColor Yellow
    }

    # --- 2. GitHub Copilot (copilot) ---
    if (Test-CliReady -Name 'copilot') {
        Write-Host "[Plugins][copilot] Comprobando marketplaces y plugins de GitHub Copilot..." -ForegroundColor Cyan
        $mpList = Invoke-NativeCapture -Name 'copilot' -CommandArgs @('plugin', 'marketplace', 'list')
        foreach ($mp in $copilotMarketplaces) {
            if ($mpList -like "*$mp*") { continue }
            if ($DryRun) {
                Write-Host "[DryRun][copilot] Registraria marketplace: copilot plugin marketplace add $mp" -ForegroundColor DarkCyan
                continue
            }
            Write-Host "[Plugins][copilot] Registrando marketplace $mp..." -ForegroundColor Cyan
            $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            & copilot plugin marketplace add $mp
            $code = $LASTEXITCODE
            $ErrorActionPreference = $prev
            if ($code -ne 0) {
                Write-Warning "[Plugins][copilot] Error registrando marketplace $mp."
            }
        }

        if (-not $InstallOnly) {
            if ($DryRun) {
                Write-Host "[DryRun][copilot] Ejecutaria: copilot plugin marketplace update" -ForegroundColor DarkCyan
            } else {
                Write-Host "[Plugins][copilot] Refrescando catalogos de marketplaces..." -ForegroundColor Cyan
                $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                & copilot plugin marketplace update
                $code = $LASTEXITCODE
                $ErrorActionPreference = $prev
                if ($code -ne 0) {
                    Write-Warning "[Plugins][copilot] Error refrescando marketplaces (codigo $code)."
                }
            }
        }

        $copilotList = Invoke-NativeCapture -Name 'copilot' -CommandArgs @('plugin', 'list')
        $copilotTargetsUnique = @($copilotTargets | Select-Object -Unique)

        foreach ($target in $copilotTargetsUnique) {
            $checkKey = if ($target -like '*@*') { $target } else { ($target -split '/')[-1] }
            if ($copilotList -like "*$checkKey*") { continue }
            if ($DryRun) {
                Write-Host "[DryRun][copilot] Instalaria: copilot plugin install $target" -ForegroundColor DarkCyan
                continue
            }
            Write-Host "[Plugins][copilot] Instalando $target..." -ForegroundColor Cyan
            $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            & copilot plugin install $target
            $code = $LASTEXITCODE
            $ErrorActionPreference = $prev
            if ($code -ne 0) {
                Write-Warning "[Plugins][copilot] Error instalando $target (codigo $code)."
            }
        }

        if (-not $InstallOnly) {
            if ($DryRun) {
                Write-Host "[DryRun][copilot] Ejecutaria: copilot plugin update --all" -ForegroundColor DarkCyan
            } else {
                Write-Host "[Plugins][copilot] Actualizando plugins instalados..." -ForegroundColor Cyan
                $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
                & copilot plugin update --all
                $code = $LASTEXITCODE
                $ErrorActionPreference = $prev
                if ($code -ne 0) {
                    Write-Warning "[Plugins][copilot] Error actualizando plugins (codigo $code)."
                }
            }
        }
        Write-Host "[OK] Plugins de GitHub Copilot verificados." -ForegroundColor Green
    } else {
        Write-Host "[SKIP] CLI 'copilot' no disponible; se omite gestion de plugins de Copilot." -ForegroundColor Yellow
    }

    # --- 3. Plugins vendoreados corporativos locales (work/manifests/vendored-plugins.json) ---
    $workVendoredManifest = Join-Path $repoRoot 'work\manifests\vendored-plugins.json'
    $vendoredScript = Join-Path $repoRoot 'scripts\sync-vendored-plugins.py'
    if (-not $NoWork -and (Test-Path $workVendoredManifest) -and (Test-Path $vendoredScript)) {
        Write-Host "[Plugins][work] Sincronizando plugins vendoreados corporativos..." -ForegroundColor Cyan
        $pyArgs = @($vendoredScript, '--repo-root', $repoRoot, '--manifest', $workVendoredManifest, '--exit-code-on-change')
        if ($DryRun) { $pyArgs += '--dry-run' }

        $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        $pyCode = 0
        try {
            if (Get-Command uv -ErrorAction SilentlyContinue) {
                & uv run python @pyArgs
                $pyCode = $LASTEXITCODE
            } elseif (Get-Command python -ErrorAction SilentlyContinue) {
                & python @pyArgs
                $pyCode = $LASTEXITCODE
            } else {
                Write-Warning "[Plugins][work] No se encontro uv/python para ejecutar sync-vendored-plugins.py."
            }
        } catch {
            Write-Warning "[Plugins][work] Error actualizando plugins vendoreados locales (red/VPN?): $_"
            $pyCode = 1
        } finally {
            $ErrorActionPreference = $prev
        }

        if ($pyCode -eq 2 -and -not $DryRun) {
            Write-Host "[Plugins][work] Cambios detectados en work/; desplegando localmente..." -ForegroundColor Cyan
            & (Join-Path $repoRoot 'sync.ps1')
        } elseif ($pyCode -ne 0 -and $pyCode -ne 2) {
            Write-Warning "[Plugins][work] Actualizacion local finalizo con advertencias (codigo $pyCode)."
        }
    }

    if ($DryRun) {
        Write-Host "[DryRun] Simulacion completada sin ejecutar cambios." -ForegroundColor Magenta
    }
} finally {
    if ($lockAcquired) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

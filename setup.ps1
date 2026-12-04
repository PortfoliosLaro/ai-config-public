<#
.SYNOPSIS
    Configura este PC Windows para usar ai-config de forma automatica en un solo paso.
.DESCRIPTION
    1. Instala el hook Git 'post-merge' para sincronizar tras cada 'git pull'.
    2. Registra una Tarea Programada de Windows al iniciar sesion (sync.ps1 -Pull).
    3. Anade los comandos 'sync-ai' y 'push-ai' al perfil de PowerShell ($PROFILE).
    4. Ejecuta la primera sincronizacion hacia ~/.gemini y ~/.copilot.
.PARAMETER NoSchedule
    Omite la creacion de la Tarea Programada de Windows.
.PARAMETER NoProfileUpdate
    Omite la actualizacion de $PROFILE.
.PARAMETER Backup
    Respalda en ~/ai-config-backups/ cualquier regla o skill existente antes de sobrescribir.
.PARAMETER InstallDeps
    Comprueba e instala dependencias de runtime para MCPs (uv/uvx y comprobacion de node/npx).
.PARAMETER InstallPlugins
    Instala de forma idempotente todos los plugins declarados en manifests/plugins.json usando los CLIs agy y copilot.
#>
[CmdletBinding()]
param(
    [switch]$NoSchedule,
    [switch]$NoProfileUpdate,
    [switch]$Backup,
    [switch]$InstallDeps,
    [switch]$InstallPlugins,
    [switch]$Clean,
    [switch]$NonInteractive
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$repoRoot = $PSScriptRoot
$syncScript = Join-Path $repoRoot 'sync.ps1'
$localConfigPath = Join-Path $repoRoot '.ai-config.local.json'

# 0. Onboarding (primer setup o -Clean)
if ($Clean -or -not (Test-Path $localConfigPath)) {
    $gitMode = 'pull-only'
    $enableWork = Test-Path (Join-Path $repoRoot 'work')
    $localRemoteUrl = ''
    $hasContext7Env = -not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable('CONTEXT7_AUTHORIZATION', 'User'))

    if (-not $NonInteractive) {
        Write-Host ""
        Write-Host "=== Configuracion inicial de ai-config ===" -ForegroundColor Cyan
        $modeAns = Read-Host "Modo Git: [1] pull-only (recomendado para equipo/consumo)  [2] pull-push (propietario/fork) [1]"
        if ($modeAns -eq '2') { $gitMode = 'pull-push' }

        if (Test-Path (Join-Path $repoRoot '.git')) {
            $gitNameAns = Read-Host "Git user.name local para ai-config (Enter para omitir)"
            if (-not [string]::IsNullOrWhiteSpace($gitNameAns)) {
                & git -C $repoRoot config --local user.name $gitNameAns
            }
            $gitEmailAns = Read-Host "Git user.email local para ai-config (Enter para omitir)"
            if (-not [string]::IsNullOrWhiteSpace($gitEmailAns)) {
                & git -C $repoRoot config --local user.email $gitEmailAns
            }
        }

        if (-not $hasContext7Env) {
            $c7Ans = Read-Host "Token CONTEXT7_AUTHORIZATION opcional para Copilot MCP (Enter para omitir)"
            if (-not [string]::IsNullOrWhiteSpace($c7Ans)) {
                [Environment]::SetEnvironmentVariable('CONTEXT7_AUTHORIZATION', $c7Ans.Trim(), 'User')
                $env:CONTEXT7_AUTHORIZATION = $c7Ans.Trim()
                $hasContext7Env = $true
                Write-Host "[OK] CONTEXT7_AUTHORIZATION guardado en variables de usuario." -ForegroundColor Green
            }
        }

        $workAns = Read-Host "¿Activar capa corporativa local 'work/' en este equipo? (s/N)"
        if ($workAns -match '^[sSyY]') {
            $enableWork = $true
            foreach ($sub in @('rules', 'skills', 'plugins', 'manifests', 'knowledge')) {
                New-Item -ItemType Directory -Path (Join-Path $repoRoot "work\$sub") -Force | Out-Null
            }
        }

        $memAns = Read-Host "URL de repo privado opcional para sincronizar tu memoria 'local/' (Enter para omitir)"
        if (-not [string]::IsNullOrWhiteSpace($memAns)) {
            $localRemoteUrl = $memAns.Trim()
            New-Item -ItemType Directory -Path (Join-Path $repoRoot 'local\knowledge') -Force | Out-Null
        }
    }

    $cfgObj = [ordered]@{
        gitMode        = $gitMode
        autoWatch      = $true
        enableWork     = $enableWork
        localRemoteUrl = $localRemoteUrl
        mcpEnv         = [ordered]@{
            CONTEXT7_AUTHORIZATION = if ($hasContext7Env) { 'configured-in-user-env' } else { 'unset' }
        }
    }
    [System.IO.File]::WriteAllText($localConfigPath, ($cfgObj | ConvertTo-Json -Depth 4) + "`n", $utf8NoBom)
    Write-Host "[OK] Configuracion local guardada en .ai-config.local.json (gitMode=$gitMode)." -ForegroundColor Green
} else {
    $gitMode = 'pull-push'
    try {
        $rawCfg = [System.IO.File]::ReadAllText($localConfigPath, $utf8NoBom)
        if (-not [string]::IsNullOrWhiteSpace($rawCfg)) {
            $parsed = $rawCfg | ConvertFrom-Json
            $p = $parsed.PSObject.Properties['gitMode']
            if ($null -ne $p -and -not [string]::IsNullOrWhiteSpace([string]$p.Value)) { $gitMode = [string]$p.Value }
        }
    } catch {}
}

if ($Clean) {
    $cleanBackup = Join-Path (Join-Path $env:USERPROFILE 'ai-config-backups') ("clean-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $stateTargets = @(
        (Join-Path $env:USERPROFILE '.gemini\config\plugins\migrated-settings'),
        (Join-Path $env:USERPROFILE '.copilot'),
        (Join-Path $env:USERPROFILE '.agents'),
        (Join-Path $env:USERPROFILE '.android-studio')
    )
    foreach ($base in $stateTargets) {
        $sf = Join-Path $base '.ai-config-managed'
        if (-not (Test-Path $sf)) { continue }
        $lines = [System.IO.File]::ReadAllLines($sf, $utf8NoBom) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        foreach ($rel in $lines) {
            $itemPath = Join-Path $base $rel
            if (Test-Path $itemPath) {
                $bDest = Join-Path $cleanBackup $rel
                New-Item -ItemType Directory -Path (Split-Path -Parent $bDest) -Force | Out-Null
                Copy-Item -Path $itemPath -Destination $bDest -Recurse -Force
                Remove-Item -Path $itemPath -Recurse -Force
            }
        }
    }
    Write-Host "[OK] Limpieza previa de -Clean completada (respaldo en $cleanBackup)." -ForegroundColor Green
}

# 1. Hook Git post-merge
$gitDir = Join-Path $repoRoot '.git'
if (Test-Path $gitDir) {
    $hooksDir = Join-Path $gitDir 'hooks'
    New-Item -ItemType Directory -Path $hooksDir -Force | Out-Null
    $postMerge = Join-Path $hooksDir 'post-merge'
    $hookBody = @"
#!/usr/bin/env sh
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$syncScript"
"@
    [System.IO.File]::WriteAllText($postMerge, ($hookBody -replace "`r`n", "`n"), $utf8NoBom)

    $preCommit = Join-Path $hooksDir 'pre-commit'
    $leakScript = (Join-Path $repoRoot 'scripts\check-leaks.py') -replace '\\', '/'
    $preCommitBody = @"
#!/usr/bin/env sh
if command -v uv >/dev/null 2>&1; then
  exec uv run python "$leakScript" --staged
elif command -v python3 >/dev/null 2>&1; then
  exec python3 "$leakScript" --staged
elif command -v python >/dev/null 2>&1; then
  exec python "$leakScript" --staged
fi
exit 0
"@
    [System.IO.File]::WriteAllText($preCommit, ($preCommitBody -replace "`r`n", "`n"), $utf8NoBom)
    Write-Host "[OK] Hooks Git post-merge y pre-commit instalados." -ForegroundColor Green
} else {
    Write-Host "[SKIP] No hay .git aun; podras re-ejecutar setup.ps1 tras 'git init' o 'git clone'." -ForegroundColor Yellow
}

# 2. Tareas Programadas: sync periodico (inicio sesion + cada 15 min) y observador en vivo (100% invisibles via wscript)
if (-not $NoSchedule) {
    $hiddenLauncher = Join-Path $repoRoot 'run-hidden.vbs'
    $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name

    $taskName = 'AI-Config-AutoSync'
    $syncTaskArgs = if ($gitMode -eq 'pull-only') { "`"$hiddenLauncher`" `"$syncScript`" -Pull" } else { "`"$hiddenLauncher`" `"$syncScript`" -Pull -Push" }
    $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument $syncTaskArgs
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $currentUser
    $trigger.Repetition = (New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 15)).Repetition
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Description 'Sincroniza ai-config (pull + push) al iniciar sesion y cada 15 min' -Force | Out-Null
    Write-Host "[OK] Tarea '$taskName' configurada en segundo plano invisible (inicio de sesion + cada 15 min)." -ForegroundColor Green

    $watchTask = 'AI-Config-Watch'
    $watchScript = Join-Path $repoRoot 'watch.ps1'
    Stop-ScheduledTask -TaskName $watchTask -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like '*ai-config\watch.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    $watchAction = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$hiddenLauncher`" `"$watchScript`""
    $watchTrigger = New-ScheduledTaskTrigger -AtLogOn -User $currentUser
    $watchSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $watchTask -Action $watchAction -Trigger $watchTrigger -Settings $watchSettings -Description 'Observa cambios en ai-config y sincroniza al instante' -Force | Out-Null
    Start-ScheduledTask -TaskName $watchTask -ErrorAction SilentlyContinue
    Write-Host "[OK] Observador en vivo '$watchTask' reiniciado en modo 100% invisible." -ForegroundColor Green

    $pluginsTask = 'AI-Config-UpdatePlugins'
    $pluginsScript = Join-Path $repoRoot 'update-plugins.ps1'
    $pluginsAction = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$hiddenLauncher`" `"$pluginsScript`""
    $pluginsTrigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 09:00
    $pluginsSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    Register-ScheduledTask -TaskName $pluginsTask -Action $pluginsAction -Trigger $pluginsTrigger -Settings $pluginsSettings -Description 'Actualiza semanalmente los plugins externos declarados en manifests/plugins.json' -Force | Out-Null
    Write-Host "[OK] Tarea semanal '$pluginsTask' configurada en segundo plano invisible (lunes 09:00)." -ForegroundColor Green
}

# 3. Funciones sync-ai, push-ai y update-ai-plugins en $PROFILE
if (-not $NoProfileUpdate) {
    $profileDir = Split-Path -Parent $PROFILE
    if (-not (Test-Path $profileDir)) { New-Item -ItemType Directory -Path $profileDir -Force | Out-Null }
    $existing = if (Test-Path $PROFILE) { [System.IO.File]::ReadAllText($PROFILE, $utf8NoBom) } else { '' }

    $markerStart = '# >>> ai-config >>>'
    $markerEnd = '# <<< ai-config <<<'
    $block = @"
$markerStart
function sync-ai {
    param([switch]`$Pull, [switch]`$Push, [switch]`$ForcePush, [switch]`$NoWork, [switch]`$DryRun, [switch]`$Backup)
    & "`$env:USERPROFILE\ai-config\sync.ps1" @PSBoundParameters
}
function push-ai {
    param([string]`$Message = "chore: actualiza ai-config")
    `$cfgPath = "`$env:USERPROFILE\ai-config\.ai-config.local.json"
    if (Test-Path `$cfgPath) {
        try {
            `$cfg = Get-Content `$cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
            `$p = `$cfg.PSObject.Properties['gitMode']
            if (`$null -ne `$p -and `$p.Value -eq 'pull-only') {
                Write-Warning "[git] Modo 'pull-only' activo en .ai-config.local.json; push-ai cancelado."
                return
            }
        } catch {}
    }
    & "`$env:USERPROFILE\ai-config\sync.ps1"
    if (-not [string]::IsNullOrWhiteSpace((git -C "`$env:USERPROFILE\ai-config" status --porcelain))) {
        git -C "`$env:USERPROFILE\ai-config" add .
        git -C "`$env:USERPROFILE\ai-config" status -s
        git -C "`$env:USERPROFILE\ai-config" commit -m `$Message
        if (`$LASTEXITCODE -eq 0) { git -C "`$env:USERPROFILE\ai-config" push }
    } else {
        Write-Host "[OK] Sin cambios pendientes para subir." -ForegroundColor Gray
    }
}
function update-ai-plugins {
    param([switch]`$InstallOnly, [switch]`$DryRun, [switch]`$NoWork)
    & "`$env:USERPROFILE\ai-config\update-plugins.ps1" @PSBoundParameters
}
function ai-doctor {
    & "`$env:USERPROFILE\ai-config\doctor.ps1"
}
function sync-memory {
    & "`$env:USERPROFILE\ai-config\scripts\sync-memory.ps1"
}
$markerEnd
"@

    $pattern = "(?s)$([regex]::Escape($markerStart)).*?$([regex]::Escape($markerEnd))"
    $updated = if ($existing -match $pattern) {
        [regex]::Replace($existing, $pattern, $block)
    } else {
        ($existing.TrimEnd() + "`r`n`r`n" + $block).TrimStart("`r", "`n")
    }

    [System.IO.File]::WriteAllText($PROFILE, $updated + "`r`n", $utf8NoBom)
    Write-Host "[OK] Funciones 'sync-ai', 'push-ai' y 'update-ai-plugins' configuradas en $PROFILE." -ForegroundColor Green
}

# 3b. Gitignore global (core.excludesfile)
if (Get-Command git -ErrorAction SilentlyContinue) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $existingExcludes = (& git config --global --get core.excludesfile 2>$null | Out-String).Trim()
    $excludesExit = $LASTEXITCODE
    $ErrorActionPreference = $prevPref

    if ($excludesExit -ne 0 -or [string]::IsNullOrWhiteSpace($existingExcludes)) {
        $defaultGitignore = (Join-Path $env:USERPROFILE '.gitignore_global') -replace '\\', '/'
        & git config --global core.excludesfile $defaultGitignore
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] Git config --global core.excludesfile configurado -> $defaultGitignore" -ForegroundColor Green
        } else {
            Write-Warning "[WARN] No se pudo configurar git config --global core.excludesfile."
        }
    } else {
        Write-Host "[OK] core.excludesfile ya configurado -> $existingExcludes" -ForegroundColor Green
    }
}

# 4. Primera sincronizacion
& $syncScript -Backup:$Backup

# 5. Dependencias de runtime para MCPs (opcional: -InstallDeps)
if ($InstallDeps) {
    Write-Host "[Deps] Comprobando dependencias de runtime para MCPs..." -ForegroundColor Cyan
    if (-not (Get-Command uvx -ErrorAction SilentlyContinue)) {
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            Write-Host "[Deps] Instalando uv/uvx via winget..." -ForegroundColor Cyan
            winget install --id astral-sh.uv -e --accept-package-agreements --accept-source-agreements
        } else {
            Write-Host "[Deps] Instalando uv/uvx via instalador oficial de Astral..." -ForegroundColor Cyan
            Invoke-RestMethod https://astral.sh/uv/install.ps1 | Invoke-Expression
        }
        $localBin = Join-Path $env:USERPROFILE '.local\bin'
        if ((Test-Path $localBin) -and ($env:PATH -notlike "*$localBin*")) {
            $env:PATH = "$localBin;$env:PATH"
        }
    } else {
        Write-Host "[OK] uv/uvx ya disponible." -ForegroundColor Green
    }

    if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            Write-Host "[Deps] Instalando Node.js LTS (node/npx) via winget..." -ForegroundColor Cyan
            winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements
        } else {
            Write-Warning "[Deps] No se encontro node/npx ni winget; instala Node.js LTS manualmente para MCPs basados en npx."
        }
    } else {
        Write-Host "[OK] node/npx ya disponible." -ForegroundColor Green
    }
}

# 6. Instalacion idempotente de plugins de Marketplace (opcional: -InstallPlugins)
if ($InstallPlugins) {
    $updatePluginsScript = Join-Path $repoRoot 'update-plugins.ps1'
    if (Test-Path $updatePluginsScript) {
        & $updatePluginsScript -InstallOnly
    } else {
        Write-Warning "[Plugins] No se encontro $updatePluginsScript."
    }
}

if (-not $InstallDeps -or -not $InstallPlugins) {
    Write-Host ""
    Write-Host "[Info] Opciones adicionales de arranque en setup.ps1:" -ForegroundColor DarkCyan
    if (-not $InstallDeps)    { Write-Host "  -InstallDeps     Comprueba e instala uv/uvx y node/npx para MCPs." -ForegroundColor Gray }
    if (-not $InstallPlugins) { Write-Host "  -InstallPlugins  Instala todos los plugins de manifests/plugins.json (agy y copilot)." -ForegroundColor Gray }
    Write-Host "  -Backup          Guarda copia previa en ~/ai-config-backups/ antes de sobrescribir." -ForegroundColor Gray
    Write-Host "  -NoSchedule      Omite tarea programada de 15 min y observador en vivo." -ForegroundColor Gray
    Write-Host "  -NoProfileUpdate Omite anadir sync-ai y push-ai al perfil de PowerShell." -ForegroundColor Gray
}

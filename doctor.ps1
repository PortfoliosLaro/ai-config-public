<#
.SYNOPSIS
    Diagnostica el estado de ai-config en este equipo Windows.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = $PSScriptRoot
$script:failCount = 0
$script:warnCount = 0

function Write-Status {
    param(
        [ValidateSet('OK', 'WARN', 'FAIL')]
        [string]$Level,
        [string]$Message
    )
    switch ($Level) {
        'OK'   { Write-Host "[OK]   $Message" -ForegroundColor Green }
        'WARN' { $script:warnCount++; Write-Host "[WARN] $Message" -ForegroundColor Yellow }
        'FAIL' { $script:failCount++; Write-Host "[FAIL] $Message" -ForegroundColor Red }
    }
}

function Test-CmdAvailable {
    param([string]$Name)
    try {
        $cmd = Get-Command $Name -ErrorAction SilentlyContinue
        return ($null -ne $cmd)
    } catch {
        return $false
    }
}

Write-Host "=== Diagnostico ai-doctor (Windows) ===" -ForegroundColor Cyan

# 1. Configuracion local (.ai-config.local.json)
$cfgPath = Join-Path $repoRoot '.ai-config.local.json'
if (Test-Path $cfgPath) {
    try {
        $cfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $pMode = $cfg.PSObject.Properties['gitMode']
        $mode = if ($null -ne $pMode) { [string]$pMode.Value } else { 'desconocido' }
        Write-Status -Level 'OK' -Message ".ai-config.local.json presente (gitMode=$mode)"
    } catch {
        Write-Status -Level 'FAIL' -Message ".ai-config.local.json invalido: $_"
    }
} else {
    Write-Status -Level 'WARN' -Message ".ai-config.local.json no existe (ejecuta setup.ps1 para onboarding)."
}

# 2. Capas local/ y work/
if (Test-Path (Join-Path $repoRoot 'local')) {
    Write-Status -Level 'OK' -Message "Capa local/ presente."
} else {
    Write-Status -Level 'OK' -Message "Capa local/ no creada aun (opcional)."
}
if (Test-Path (Join-Path $repoRoot 'work')) {
    Write-Status -Level 'OK' -Message "Capa work/ corporativa ACTIVA."
} else {
    Write-Status -Level 'OK' -Message "Capa work/ no presente (modo estandar)."
}

# 3. Git y hooks
if (Test-Path (Join-Path $repoRoot '.git')) {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $originUrl = (& git -C $repoRoot remote get-url origin 2>$null | Out-String).Trim()
    $excludes = (& git config --global --get core.excludesfile 2>$null | Out-String).Trim()
    $ErrorActionPreference = $prev
    if ($originUrl) { Write-Status -Level 'OK' -Message "Remoto origin: $originUrl" }
    else { Write-Status -Level 'WARN' -Message "Remoto origin no configurado." }

    foreach ($hk in @('post-merge', 'pre-commit')) {
        if (Test-Path (Join-Path $repoRoot ".git\hooks\$hk")) {
            Write-Status -Level 'OK' -Message "Hook Git '$hk' instalado."
        } else {
            Write-Status -Level 'WARN' -Message "Hook Git '$hk' no encontrado (ejecuta setup.ps1)."
        }
    }

    if ($excludes) {
        Write-Status -Level 'OK' -Message "core.excludesfile -> $excludes"
    } else {
        Write-Status -Level 'WARN' -Message "core.excludesfile global no configurado."
    }
} else {
    Write-Status -Level 'FAIL' -Message "No hay repositorio .git en $repoRoot."
}

# 4. Binarios y CLIs
foreach ($bin in @('git', 'uv', 'uvx', 'npx', 'agy', 'copilot')) {
    if (Test-CmdAvailable -Name $bin) {
        Write-Status -Level 'OK' -Message "CLI disponible: $bin"
    } else {
        $lvl = if ($bin -in @('git')) { 'FAIL' } else { 'WARN' }
        Write-Status -Level $lvl -Message "CLI no encontrado en PATH (o inaccesible): $bin"
    }
}

# 5. Variables de entorno MCP
$c7 = [Environment]::GetEnvironmentVariable('CONTEXT7_AUTHORIZATION', 'User')
if ([string]::IsNullOrWhiteSpace($c7)) { $c7 = $env:CONTEXT7_AUTHORIZATION }
if (-not [string]::IsNullOrWhiteSpace($c7)) {
    Write-Status -Level 'OK' -Message "CONTEXT7_AUTHORIZATION configurada."
} else {
    Write-Status -Level 'WARN' -Message "CONTEXT7_AUTHORIZATION no definida (requerida solo para Context7 en Copilot MCP)."
}

# 6. Longitud de memory-index.md
foreach ($memRel in @('local\knowledge\memory-index.md', 'work\knowledge\memory-index.md')) {
    $memPath = Join-Path $repoRoot $memRel
    if (Test-Path $memPath) {
        $lineCount = @(Get-Content $memPath -Encoding UTF8).Count
        if ($lineCount -gt 100) {
            Write-Status -Level 'WARN' -Message "$memRel tiene $lineCount lineas (>100); conviene compactarlo con /tabula."
        } else {
            Write-Status -Level 'OK' -Message "$memRel ($lineCount lineas)."
        }
    }
}

# 7. Tareas programadas
foreach ($tName in @('AI-Config-AutoSync', 'AI-Config-Watch', 'AI-Config-UpdatePlugins')) {
    try {
        $t = Get-ScheduledTask -TaskName $tName -ErrorAction SilentlyContinue
        if ($null -ne $t) {
            Write-Status -Level 'OK' -Message "Tarea programada '$tName' registrada ($($t.State))."
        } else {
            Write-Status -Level 'WARN' -Message "Tarea programada '$tName' no registrada."
        }
    } catch {
        Write-Status -Level 'WARN' -Message "No se pudo consultar tarea '$tName': $_"
    }
}

Write-Host ""
Write-Host "Resumen: $script:failCount fallo(s), $script:warnCount advertencia(s)." -ForegroundColor Cyan
if ($script:failCount -gt 0) { exit 1 }
exit 0

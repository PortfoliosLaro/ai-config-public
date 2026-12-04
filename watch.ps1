<#
.SYNOPSIS
    Observa cambios en ai-config y dispara sync.ps1 -Pull -Push tras 3 segundos de pausa.
#>
[CmdletBinding()]
param()

$repoRoot = $PSScriptRoot
$syncScript = Join-Path $repoRoot 'sync.ps1'
$logFile = Join-Path $repoRoot 'watch.log'
$localConfigPath = Join-Path $repoRoot '.ai-config.local.json'

function Get-WatchGitMode {
    if (-not (Test-Path $localConfigPath)) { return 'pull-push' }
    try {
        $raw = Get-Content $localConfigPath -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { return 'pull-push' }
        $cfg = $raw | ConvertFrom-Json
        $prop = $cfg.PSObject.Properties['gitMode']
        if ($null -ne $prop -and -not [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
            return [string]$prop.Value
        }
    } catch {}
    return 'pull-push'
}

function Write-WatchLog {
    param([string]$Text)
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Text"
    Add-Content -Path $logFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

$watcher = [System.IO.FileSystemWatcher]::new($repoRoot)
$watcher.IncludeSubdirectories = $true
$watcher.NotifyFilter = [System.IO.NotifyFilters]'FileName, DirectoryName, LastWrite'

$pending = $false
$lastEvent = [datetime]::MinValue

Write-WatchLog "Watcher iniciado en $repoRoot"

try {
    while ($true) {
        $result = $watcher.WaitForChanged([System.IO.WatcherChangeTypes]::All, 1000)
        if (-not $result.TimedOut) {
            $rel = $result.Name
            if ($rel -and $rel -notmatch '^(\.git(\\|$)|work(\\|$)|local(\\|$)|docs(\\|$)|watch\.log$|\.ai-config\.local\.json$)') {
                $pending = $true
                $lastEvent = Get-Date
            }
            continue
        }

        if ($pending -and ((Get-Date) - $lastEvent).TotalSeconds -ge 3) {
            $pending = $false
            $gitMode = Get-WatchGitMode
            if ($gitMode -eq 'pull-only') {
                Write-WatchLog "Cambio detectado (pull-only); ejecutando sync.ps1 local"
                try {
                    & $syncScript | Out-Null
                    Write-WatchLog "Sync local completado correctamente"
                } catch {
                    Write-WatchLog "ERROR en sync local: $_"
                }
            } else {
                Write-WatchLog "Cambio detectado; ejecutando sync.ps1 -Pull -Push"
                try {
                    & $syncScript -Pull -Push | Out-Null
                    Write-WatchLog "Sync completado correctamente"
                } catch {
                    Write-WatchLog "ERROR en auto-sync: $_"
                }
            }
        }
    }
} finally {
    $watcher.Dispose()
}

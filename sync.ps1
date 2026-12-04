<#
.SYNOPSIS
    Sincroniza rules, skills, agents, hooks, mcps y plugins desde ai-config hacia Gemini Antigravity y GitHub Copilot.
.DESCRIPTION
    Fuente unica de verdad multi-agente con filtrado inteligente por cliente:
    - Soporta frontmatter 'targets: [gemini]' o 'targets: [copilot]' en rules y agents.
    - Soporta bloques condicionales <!-- target:gemini --> y <!-- target:copilot --> en Markdown.
    - Despliega mcps/ y hooks/ especificos por cliente sin redundancias.
    - Soporta capa opcional 'work/' (ignorada en Git) y limpieza automatica de obsoletos.
.PARAMETER NoWork
    Excluye la carpeta work/ aunque exista localmente.
.PARAMETER Pull
    Ejecuta 'git pull' antes de desplegar.
.PARAMETER DryRun
    Muestra los destinos y conteos sin modificar archivos.
.PARAMETER Backup
    Guarda copia de seguridad en ~/ai-config-backups/<fecha> antes de sobrescribir destinos existentes.
.PARAMETER Push
    Si hay cambios en la capa comun (fuera de work/), hace commit y push automatico a GitHub.
.PARAMETER Message
    Mensaje de commit opcional al usar -Push.
#>
[CmdletBinding()]
param(
    [switch]$NoWork,
    [switch]$Pull,
    [switch]$DryRun,
    [switch]$Backup,
    [switch]$Push,
    [switch]$ForcePush,
    [string]$Message = "chore(ai-config): auto-sync $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Evita ejecuciones concurrentes entre watcher, timer y llamadas manuales
$mutex = [System.Threading.Mutex]::new($false, 'Local\AIConfigSyncLock')
$lockAcquired = $false
try {
    $lockAcquired = $mutex.WaitOne(15000)
} catch [System.Threading.AbandonedMutexException] {
    $lockAcquired = $true
}
if (-not $lockAcquired) {
    Write-Warning "Otra sincronizacion de ai-config esta en curso; se omite esta ejecucion."
    return
}

try {

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$repoRoot = $PSScriptRoot
$localRoot = Join-Path $repoRoot 'local'
$useLocal = Test-Path $localRoot
$workRoot = Join-Path $repoRoot 'work'
$useWork = (-not $NoWork) -and (Test-Path $workRoot)
$backupRoot = Join-Path (Join-Path $env:USERPROFILE 'ai-config-backups') (Get-Date -Format 'yyyyMMdd-HHmmss')

function Get-JsonProp {
    param(
        [Parameter(ValueFromPipeline = $false)]$Obj,
        [string]$Name,
        $Default = $null
    )
    if ($null -eq $Obj) { return $Default }
    $prop = $Obj.PSObject.Properties[$Name]
    if ($null -eq $prop) { return $Default }
    return $prop.Value
}

$localConfigPath = Join-Path $repoRoot '.ai-config.local.json'
$localConfig = $null
if (Test-Path $localConfigPath) {
    $rawCfg = [System.IO.File]::ReadAllText($localConfigPath, $utf8NoBom)
    if (-not [string]::IsNullOrWhiteSpace($rawCfg)) {
        try {
            $localConfig = $rawCfg | ConvertFrom-Json
        } catch {
            Write-Warning "No se pudo parsear .ai-config.local.json: $_"
        }
    }
}

$gitMode = [string](Get-JsonProp -Obj $localConfig -Name 'gitMode' -Default 'pull-push')
$localRemoteUrl = [string](Get-JsonProp -Obj $localConfig -Name 'localRemoteUrl' -Default '')

if ($Push -and $gitMode -eq 'pull-only' -and -not $ForcePush) {
    Write-Warning "[git] Modo 'pull-only' activo en .ai-config.local.json; se omite -Push (usa -ForcePush para forzar)."
    $Push = $false
}

function Backup-ExistingTarget {
    param(
        [string]$TargetPath,
        [string]$Area,
        [string]$RelativePath
    )

    if (-not $Backup -or -not (Test-Path $TargetPath)) { return }
    $backupDest = Join-Path (Join-Path $backupRoot $Area) $RelativePath
    if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($localRemoteUrl)) {
    $syncMemoryScript = Join-Path $repoRoot 'scripts\sync-memory.ps1'
    if (Test-Path $syncMemoryScript) {
        & $syncMemoryScript
    }
}

if ($DryRun) {
        Write-Host "[DryRun][Backup] Respaldaria: $TargetPath -> $backupDest" -ForegroundColor DarkCyan
        return
    }
    New-Item -ItemType Directory -Path (Split-Path -Parent $backupDest) -Force | Out-Null
    Copy-Item -Path $TargetPath -Destination $backupDest -Recurse -Force
}

$hasGit = Test-Path (Join-Path $repoRoot '.git')
$didCommit = $false

function Invoke-Git {
    param(
        [string[]]$GitArgs,
        [switch]$PassThruOutput
    )
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & git -C $repoRoot @GitArgs 2>&1
        $exit = $LASTEXITCODE
        if ($PassThruOutput) {
            return ,($output | ForEach-Object { "$_" })
        }
        return [int]$exit
    } finally {
        $ErrorActionPreference = $prev
    }
}

if ($Push -and -not $DryRun) {
    if ($hasGit) {
        $dirty = Invoke-Git -GitArgs @('status', '--porcelain') -PassThruOutput
        if ($dirty) {
            Write-Host "[git] Guardando cambios locales de ai-config..." -ForegroundColor Cyan
            $code = Invoke-Git -GitArgs @('add', '-A')
            if ($code -ne 0) { throw "git add fallo con codigo $code." }
            $code = Invoke-Git -GitArgs @('commit', '-m', $Message)
            if ($code -ne 0) { throw "git commit fallo con codigo $code." }
            $didCommit = $true
        }
    } else {
        Write-Warning "No existe repositorio Git en $repoRoot; se omite -Push."
    }
}

if ($Pull) {
    if ($hasGit) {
        Write-Host "[git] Ejecutando pull en $repoRoot..." -ForegroundColor Cyan
        $code = if ($Push) {
            Invoke-Git -GitArgs @('pull', '--rebase', '--autostash')
        } else {
            Invoke-Git -GitArgs @('pull', '--ff-only')
        }
        if ($code -ne 0) {
            throw "git pull fallo con codigo $code. Revisa conflictos antes de sincronizar."
        }
    } else {
        Write-Warning "No existe repositorio Git en $repoRoot; se omite -Pull."
    }
}

function Get-SourceItems {
    param(
        [string]$SubFolder,
        [ValidateSet('File', 'Directory')]
        [string]$Kind,
        [string]$Filter = '*'
    )

    $items = [ordered]@{}
    $roots = @($repoRoot)
    if ($useLocal) { $roots += $localRoot }
    if ($useWork) { $roots += $workRoot }

    foreach ($r in $roots) {
        $dir = Join-Path $r $SubFolder
        if (-not (Test-Path $dir)) { continue }

        $found = if ($Kind -eq 'File') {
            Get-ChildItem -Path $dir -File -Filter $Filter | Where-Object { $_.Name -ne '.gitkeep' }
        } else {
            Get-ChildItem -Path $dir -Directory
        }

        foreach ($item in $found) {
            $items[$item.Name] = $item.FullName
        }
    }
    return $items
}

function Test-TargetAllowed {
    param(
        [string]$Content,
        [ValidateSet('gemini', 'copilot', 'agents')]
        [string]$Target
    )

    $normalized = $Content -replace "`r`n", "`n"
    if ($normalized -notmatch '(?s)^---\n(.*?)\n---') { return $true }
    $fm = $Matches[1]
    if ($fm -match '(?m)^\s*targets:\s*\[([^\]]+)\]') {
        $list = $Matches[1] -split ',' | ForEach-Object { $_.Trim().Trim('"', "'").ToLowerInvariant() }
        return $list -contains $Target
    }
    return $true
}

function Filter-TargetBlocks {
    param(
        [string]$Body,
        [ValidateSet('gemini', 'copilot', 'agents')]
        [string]$Target
    )

    if ($Target -eq 'agents') {
        $out = [regex]::Replace($Body, "(?s)<!--\s*target:(?:gemini|copilot)\s*-->.*?<!--\s*/target:(?:gemini|copilot)\s*-->\n?", '')
        $out = [regex]::Replace($out, "<!--\s*/?target:agents\s*-->\n?", '')
        $out = [regex]::Replace($out, "\n{3,}", "`n`n")
        return $out.Trim() + "`n"
    }
    $other = if ($Target -eq 'gemini') { 'copilot' } else { 'gemini' }
    $out = [regex]::Replace($Body, "(?s)<!--\s*target:$other\s*-->.*?<!--\s*/target:$other\s*-->\n?", '')
    $out = [regex]::Replace($out, "<!--\s*/?target:$Target\s*-->\n?", '')
    $out = [regex]::Replace($out, "\n{3,}", "`n`n")
    return $out.Trim() + "`n"
}

function Format-MarkdownForTarget {
    param(
        [string]$Content,
        [string]$ItemName,
        [ValidateSet('gemini', 'copilot', 'agents')]
        [string]$Target,
        [switch]$IsRule
    )

    $normalized = $Content -replace "`r`n", "`n"
    if ($normalized -notmatch '(?s)^---\n(.*?)\n---\n?(.*)$') {
        return Filter-TargetBlocks -Body $normalized -Target $Target
    }

    $frontmatter = $Matches[1]
    $body = Filter-TargetBlocks -Body $Matches[2].TrimStart("`n") -Target $Target

    $isAlwaysOn = $frontmatter -match '(?m)^trigger:\s*always_on\s*$'
    $keptLines = [System.Collections.Generic.List[string]]::new()
    $hasDescription = $false

    foreach ($line in ($frontmatter -split "`n")) {
        if ($line -match '^\s*targets:\s*') { continue }
        if ($Target -eq 'copilot' -and $IsRule -and $line -match '^\s*trigger:\s*') { continue }
        if ($line -match '^\s*description:\s*') { $hasDescription = $true }
        if (-not [string]::IsNullOrWhiteSpace($line)) {
            $keptLines.Add($line)
        }
    }

    if ($Target -eq 'copilot' -and $IsRule -and $isAlwaysOn) {
        if (-not $hasDescription) {
            $keptLines.Insert(0, "description: `"Apply personal rule $ItemName across all tasks.`"")
        }
        $keptLines.Add('applyTo: "**"')
    }

    $newFm = ($keptLines -join "`n")
    return "---`n$newFm`n---`n`n$body"
}

function Sync-DirectoryMirror {
    param(
        [string]$Source,
        [string]$Destination
    )

    if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($localRemoteUrl)) {
    $syncMemoryScript = Join-Path $repoRoot 'scripts\sync-memory.ps1'
    if (Test-Path $syncMemoryScript) {
        & $syncMemoryScript
    }
}

if ($DryRun) { return }
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    & robocopy $Source $Destination /MIR /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) {
        throw "robocopy fallo ($LASTEXITCODE) al sincronizar '$Source' -> '$Destination'"
    }
}

function Update-ManagedStateAndPrune {
    param(
        [string]$StateFile,
        [string[]]$CurrentRelativePaths = @(),
        [string]$BaseDir
    )

    $previous = @()
    if (Test-Path $StateFile) {
        $previous = [System.IO.File]::ReadAllLines($StateFile, $utf8NoBom) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    }

    $currentSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($p in $CurrentRelativePaths) { [void]$currentSet.Add($p) }

    foreach ($oldRel in $previous) {
        if (-not $currentSet.Contains($oldRel)) {
            $target = Join-Path $BaseDir $oldRel
            if (Test-Path $target) {
                if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($localRemoteUrl)) {
    $syncMemoryScript = Join-Path $repoRoot 'scripts\sync-memory.ps1'
    if (Test-Path $syncMemoryScript) {
        & $syncMemoryScript
    }
}

if ($DryRun) {
                    Write-Host "[DryRun][Prune] Eliminaria: $target" -ForegroundColor DarkYellow
                } else {
                    Remove-Item -Path $target -Recurse -Force
                    Write-Host "[Prune] Eliminado obsoleto: $oldRel" -ForegroundColor DarkYellow
                }
            }
        }
    }

    if (-not $DryRun) {
        [string[]]$sorted = @($CurrentRelativePaths | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
        [System.IO.File]::WriteAllLines($StateFile, $sorted, $utf8NoBom)
    }
}

function Sync-GlobalGitignore {
    $templatePath = Join-Path $repoRoot 'git\gitignore_global'
    if (-not (Test-Path $templatePath)) { return }

    $configured = $null
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $out = (& git config --global --get core.excludesfile 2>$null | Out-String).Trim()
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($out)) {
                $configured = $out
            }
        } finally {
            $ErrorActionPreference = $prev
        }
    }

    if ($configured) {
        $expanded = $configured
        if ($expanded -match '^~[/\\](.*)$') {
            $expanded = Join-Path $env:USERPROFILE $Matches[1]
        } elseif ($expanded -eq '~') {
            $expanded = $env:USERPROFILE
        }
        $targetPath = $expanded -replace '/', '\'
    } else {
        $targetPath = Join-Path $env:USERPROFILE '.gitignore_global'
        $gitDisplay = $targetPath -replace '\\', '/'
        Write-Warning "[Git] core.excludesfile global no configurado. Ejecuta setup.ps1 o 'git config --global core.excludesfile $gitDisplay'."
    }

    $templateLines = [System.IO.File]::ReadAllLines($templatePath, $utf8NoBom)
    $requiredPatterns = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $templateLines) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith('#')) { continue }
        $requiredPatterns.Add($trimmed)
    }

    if (-not (Test-Path $targetPath)) {
        if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($localRemoteUrl)) {
    $syncMemoryScript = Join-Path $repoRoot 'scripts\sync-memory.ps1'
    if (Test-Path $syncMemoryScript) {
        & $syncMemoryScript
    }
}

if ($DryRun) {
            Write-Host "[DryRun][Git] Crearia $targetPath desde git/gitignore_global" -ForegroundColor DarkCyan
            return
        }
        $parentDir = Split-Path -Parent $targetPath
        if ($parentDir -and -not (Test-Path $parentDir)) {
            New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
        }
        [System.IO.File]::WriteAllText($targetPath, ($templateLines -join "`n") + "`n", $utf8NoBom)
        Write-Host "[OK] Gitignore global creado -> $targetPath" -ForegroundColor Green
        return
    }

    $existingRaw = [System.IO.File]::ReadAllText($targetPath, $utf8NoBom)
    $existingSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($line in ($existingRaw -split "`r?`n")) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith('#')) { continue }
        [void]$existingSet.Add($trimmed)
    }

    $missing = [System.Collections.Generic.List[string]]::new()
    foreach ($pattern in $requiredPatterns) {
        if (-not $existingSet.Contains($pattern)) {
            $missing.Add($pattern)
            [void]$existingSet.Add($pattern)
        }
    }

    if ($missing.Count -eq 0) {
        Write-Host "[OK] Gitignore global actualizado -> $targetPath" -ForegroundColor Green
        return
    }

    if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($localRemoteUrl)) {
    $syncMemoryScript = Join-Path $repoRoot 'scripts\sync-memory.ps1'
    if (Test-Path $syncMemoryScript) {
        & $syncMemoryScript
    }
}

if ($DryRun) {
        Write-Host "[DryRun][Git] Anadiria a ${targetPath}: $($missing -join ', ')" -ForegroundColor DarkCyan
        return
    }

    Backup-ExistingTarget -TargetPath $targetPath -Area 'git' -RelativePath ([System.IO.Path]::GetFileName($targetPath))
    $newline = if ($existingRaw.Contains("`r`n")) { "`r`n" } else { "`n" }
    $prefix = if ($existingRaw.Length -eq 0) { '' } elseif ($existingRaw.EndsWith("`n")) { '' } else { $newline }
    $header = if ($existingRaw -match '(?m)^#\s*ai-config\s*$') { '' } else { "# ai-config$newline" }
    $addition = $header + ($missing -join $newline) + $newline
    [System.IO.File]::WriteAllText($targetPath, $existingRaw + $prefix + $addition, $utf8NoBom)
    Write-Host "[OK] Gitignore global actualizado (+$($missing.Count) patrones) -> $targetPath" -ForegroundColor Green
}

$rules = Get-SourceItems -SubFolder 'rules' -Kind 'File' -Filter '*.md'
$skills = Get-SourceItems -SubFolder 'skills' -Kind 'Directory'
$agents = Get-SourceItems -SubFolder 'agents' -Kind 'File' -Filter '*.md'
$plugins = Get-SourceItems -SubFolder 'plugins' -Kind 'Directory'
$androidStudioSkills = Get-SourceItems -SubFolder 'android-studio\skills' -Kind 'Directory'
$geminiHooks = Get-SourceItems -SubFolder 'hooks\gemini' -Kind 'File'
$copilotHooks = Get-SourceItems -SubFolder 'hooks\copilot' -Kind 'File'

function Get-MemoryIndexContent {
    $sections = [System.Collections.Generic.List[string]]::new()
    $localIdx = Join-Path $localRoot 'knowledge\memory-index.md'
    if (Test-Path $localIdx) {
        $txt = ([System.IO.File]::ReadAllText($localIdx, $utf8NoBom)).Trim()
        if (-not [string]::IsNullOrWhiteSpace($txt)) {
            $sections.Add("## Memoria personal (local)`n`n$txt")
        }
    }
    if ($useWork) {
        $workIdx = Join-Path $workRoot 'knowledge\memory-index.md'
        if (Test-Path $workIdx) {
            $txt = ([System.IO.File]::ReadAllText($workIdx, $utf8NoBom)).Trim()
            if (-not [string]::IsNullOrWhiteSpace($txt)) {
                $sections.Add("## Memoria corporativa (work)`n`n$txt")
            }
        }
    }
    if ($sections.Count -eq 0) { return $null }
    $body = $sections -join "`n`n"
    return "---`ntrigger: always_on`ndescription: `"Indice compacto de aprendizajes previos de Tabula (auto-generado por ai-config).`"`n---`n`n# Memoria tecnica activa`n`n$body`n"
}

$memoryIndexRaw = Get-MemoryIndexContent

Write-Host "Fuente: $repoRoot (capa local/: $(if ($useLocal) { 'ACTIVA' } else { 'no presente' }), capa work/: $(if ($useWork) { 'ACTIVA' } else { 'no presente/excluida' }))" -ForegroundColor Cyan
Write-Host "Detectado: $($rules.Count) reglas, $($skills.Count) skills, $($agents.Count) agents, $($plugins.Count) plugins propios, $($androidStudioSkills.Count) skills Android Studio." -ForegroundColor Gray

# --- Destino 1: Gemini Antigravity ---
$geminiRoot = Join-Path $env:USERPROFILE '.gemini'
if (Test-Path $geminiRoot) {
    $pluginDir = Join-Path $geminiRoot 'config\plugins\migrated-settings'
    $geminiRulesDir = Join-Path $pluginDir 'rules'
    $geminiSkillsDir = Join-Path $pluginDir 'skills'
    $geminiAgentsDir = Join-Path $pluginDir 'agents'
    $geminiHooksDir = Join-Path $pluginDir 'hooks'
    $geminiManaged = [System.Collections.Generic.List[string]]::new()

    if (-not $DryRun) {
        New-Item -ItemType Directory -Path $geminiRulesDir, $geminiSkillsDir -Force | Out-Null
        $pluginJsonPath = Join-Path $pluginDir 'plugin.json'
        if (-not (Test-Path $pluginJsonPath)) {
            $defaultPluginJson = @"
{
  "name": "migrated-settings",
  "displayName": "Personal AI Config",
  "version": "2.0.0",
  "description": "Reglas globales, skills, agentes y MCPs sincronizados desde ai-config."
}
"@
            [System.IO.File]::WriteAllText($pluginJsonPath, $defaultPluginJson, $utf8NoBom)
        }
    }

    foreach ($entry in $rules.GetEnumerator()) {
        $raw = [System.IO.File]::ReadAllText($entry.Value, $utf8NoBom)
        if (-not (Test-TargetAllowed -Content $raw -Target 'gemini')) { continue }
        $dest = Join-Path $geminiRulesDir $entry.Key
        $geminiManaged.Add("rules\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'gemini' -RelativePath "rules\$($entry.Key)"
        if (-not $DryRun) {
            $baseName = [System.IO.Path]::GetFileNameWithoutExtension($entry.Key)
            $formatted = Format-MarkdownForTarget -Content $raw -ItemName $baseName -Target 'gemini' -IsRule
            [System.IO.File]::WriteAllText($dest, $formatted, $utf8NoBom)
        }
    }

    foreach ($entry in $skills.GetEnumerator()) {
        $skillMdSrc = Join-Path $entry.Value 'SKILL.md'
        $skillRaw = if (Test-Path $skillMdSrc) { [System.IO.File]::ReadAllText($skillMdSrc, $utf8NoBom) } else { $null }
        if ($skillRaw -and -not (Test-TargetAllowed -Content $skillRaw -Target 'gemini')) { continue }
        $dest = Join-Path $geminiSkillsDir $entry.Key
        $geminiManaged.Add("skills\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'gemini' -RelativePath "skills\$($entry.Key)"
        Sync-DirectoryMirror -Source $entry.Value -Destination $dest
        if (-not $DryRun -and $skillRaw) {
            $formattedSkill = Format-MarkdownForTarget -Content $skillRaw -ItemName $entry.Key -Target 'gemini'
            [System.IO.File]::WriteAllText((Join-Path $dest 'SKILL.md'), $formattedSkill, $utf8NoBom)
        }
    }

    foreach ($entry in $agents.GetEnumerator()) {
        $raw = [System.IO.File]::ReadAllText($entry.Value, $utf8NoBom)
        if (-not (Test-TargetAllowed -Content $raw -Target 'gemini')) { continue }
        $dest = Join-Path $geminiAgentsDir $entry.Key
        $geminiManaged.Add("agents\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'gemini' -RelativePath "agents\$($entry.Key)"
        if (-not $DryRun) {
            New-Item -ItemType Directory -Path $geminiAgentsDir -Force | Out-Null
            $baseName = [System.IO.Path]::GetFileNameWithoutExtension($entry.Key)
            $formatted = Format-MarkdownForTarget -Content $raw -ItemName $baseName -Target 'gemini'
            [System.IO.File]::WriteAllText($dest, $formatted, $utf8NoBom)
        }
    }

    foreach ($entry in $geminiHooks.GetEnumerator()) {
        $dest = Join-Path $geminiHooksDir $entry.Key
        $geminiManaged.Add("hooks\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'gemini' -RelativePath "hooks\$($entry.Key)"
        if (-not $DryRun) {
            New-Item -ItemType Directory -Path $geminiHooksDir -Force | Out-Null
            Copy-Item -Path $entry.Value -Destination $dest -Force
        }
    }

    if ($memoryIndexRaw) {
        $memDest = Join-Path $geminiRulesDir 'zz-memory-index.md'
        $geminiManaged.Add('rules\zz-memory-index.md')
        if (-not $DryRun) {
            $formattedMem = Format-MarkdownForTarget -Content $memoryIndexRaw -ItemName 'zz-memory-index' -Target 'gemini' -IsRule
            [System.IO.File]::WriteAllText($memDest, $formattedMem, $utf8NoBom)
        }
    }

    $geminiMcpSrc = Join-Path $repoRoot 'mcps\gemini.json'
    if (Test-Path $geminiMcpSrc) {
        $dest = Join-Path $pluginDir 'mcp_config.json'
        Backup-ExistingTarget -TargetPath $dest -Area 'gemini' -RelativePath 'mcp_config.json'
        if (-not $DryRun) {
            $mcpText = [System.IO.File]::ReadAllText($geminiMcpSrc, $utf8NoBom)
            [System.IO.File]::WriteAllText($dest, $mcpText, $utf8NoBom)
        }
    }

    Update-ManagedStateAndPrune -StateFile (Join-Path $pluginDir '.ai-config-managed') -CurrentRelativePaths $geminiManaged.ToArray() -BaseDir $pluginDir

    foreach ($entry in $plugins.GetEnumerator()) {
        $dest = Join-Path $geminiRoot "config\plugins\$($entry.Key)"
        Sync-DirectoryMirror -Source $entry.Value -Destination $dest
    }

    Write-Host "[OK] Gemini Antigravity sincronizado -> $pluginDir" -ForegroundColor Green
} else {
    Write-Host "[SKIP] No se encontro $geminiRoot" -ForegroundColor Yellow
}

# --- Destino 2: GitHub Copilot ---
$copilotRoot = Join-Path $env:USERPROFILE '.copilot'
if (Test-Path $copilotRoot) {
    $copilotInstrDir = Join-Path $copilotRoot 'instructions'
    $copilotSkillsDir = Join-Path $copilotRoot 'skills'
    $copilotAgentsDir = Join-Path $copilotRoot 'agents'
    $copilotHooksDir = Join-Path $copilotRoot 'hooks'
    $copilotManaged = [System.Collections.Generic.List[string]]::new()

    if (-not $DryRun) {
        New-Item -ItemType Directory -Path $copilotInstrDir, $copilotSkillsDir -Force | Out-Null
    }

    foreach ($entry in $rules.GetEnumerator()) {
        $raw = [System.IO.File]::ReadAllText($entry.Value, $utf8NoBom)
        if (-not (Test-TargetAllowed -Content $raw -Target 'copilot')) { continue }
        $baseName = [System.IO.Path]::GetFileNameWithoutExtension($entry.Key)
        $instrName = "$baseName.instructions.md"
        $dest = Join-Path $copilotInstrDir $instrName
        $copilotManaged.Add("instructions\$instrName")
        Backup-ExistingTarget -TargetPath $dest -Area 'copilot' -RelativePath "instructions\$instrName"
        if (-not $DryRun) {
            $converted = Format-MarkdownForTarget -Content $raw -ItemName $baseName -Target 'copilot' -IsRule
            [System.IO.File]::WriteAllText($dest, $converted, $utf8NoBom)
        }
    }

    foreach ($entry in $skills.GetEnumerator()) {
        $skillMdSrc = Join-Path $entry.Value 'SKILL.md'
        $skillRaw = if (Test-Path $skillMdSrc) { [System.IO.File]::ReadAllText($skillMdSrc, $utf8NoBom) } else { $null }
        if ($skillRaw -and -not (Test-TargetAllowed -Content $skillRaw -Target 'copilot')) { continue }
        $dest = Join-Path $copilotSkillsDir $entry.Key
        $copilotManaged.Add("skills\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'copilot' -RelativePath "skills\$($entry.Key)"
        Sync-DirectoryMirror -Source $entry.Value -Destination $dest
        if (-not $DryRun -and $skillRaw) {
            $formattedSkill = Format-MarkdownForTarget -Content $skillRaw -ItemName $entry.Key -Target 'copilot'
            [System.IO.File]::WriteAllText((Join-Path $dest 'SKILL.md'), $formattedSkill, $utf8NoBom)
        }
    }

    foreach ($entry in $agents.GetEnumerator()) {
        $raw = [System.IO.File]::ReadAllText($entry.Value, $utf8NoBom)
        if (-not (Test-TargetAllowed -Content $raw -Target 'copilot')) { continue }
        $dest = Join-Path $copilotAgentsDir $entry.Key
        $copilotManaged.Add("agents\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'copilot' -RelativePath "agents\$($entry.Key)"
        if (-not $DryRun) {
            New-Item -ItemType Directory -Path $copilotAgentsDir -Force | Out-Null
            $baseName = [System.IO.Path]::GetFileNameWithoutExtension($entry.Key)
            $formatted = Format-MarkdownForTarget -Content $raw -ItemName $baseName -Target 'copilot'
            [System.IO.File]::WriteAllText($dest, $formatted, $utf8NoBom)
        }
    }

    foreach ($entry in $copilotHooks.GetEnumerator()) {
        $dest = Join-Path $copilotHooksDir $entry.Key
        $copilotManaged.Add("hooks\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'copilot' -RelativePath "hooks\$($entry.Key)"
        if (-not $DryRun) {
            New-Item -ItemType Directory -Path $copilotHooksDir -Force | Out-Null
            Copy-Item -Path $entry.Value -Destination $dest -Force
        }
    }

    if ($memoryIndexRaw) {
        $memInstrName = 'zz-memory-index.instructions.md'
        $memDest = Join-Path $copilotInstrDir $memInstrName
        $copilotManaged.Add("instructions\$memInstrName")
        if (-not $DryRun) {
            $convertedMem = Format-MarkdownForTarget -Content $memoryIndexRaw -ItemName 'zz-memory-index' -Target 'copilot' -IsRule
            [System.IO.File]::WriteAllText($memDest, $convertedMem, $utf8NoBom)
        }
    }

    $copilotMcpSrc = Join-Path $repoRoot 'mcps\copilot.json'
    if (Test-Path $copilotMcpSrc) {
        $dest = Join-Path $copilotRoot 'mcp-config.json'
        Backup-ExistingTarget -TargetPath $dest -Area 'copilot' -RelativePath 'mcp-config.json'
        if (-not $DryRun) {
            $mcpText = [System.IO.File]::ReadAllText($copilotMcpSrc, $utf8NoBom)
            [System.IO.File]::WriteAllText($dest, $mcpText, $utf8NoBom)
        }
    }

    Update-ManagedStateAndPrune -StateFile (Join-Path $copilotRoot '.ai-config-managed') -CurrentRelativePaths $copilotManaged.ToArray() -BaseDir $copilotRoot

    Write-Host "[OK] GitHub Copilot sincronizado -> $copilotRoot" -ForegroundColor Green
} else {
    Write-Host "[SKIP] No se encontro $copilotRoot" -ForegroundColor Yellow
}

# --- Destino 3: Estandar Agent Skills (~/.agents/skills) ---
# Nota: Gemini Antigravity ya descubre ~/.agents/skills/ ademas de migrated-settings/skills/.
# Si existe ~/.gemini, se omite el despliegue en ~/.agents/skills/ (y se podan solo las gestionadas por ai-config)
# para evitar skills duplicadas en Antigravity y conservar el filtrado <!-- target:gemini -->.
$agentsRoot = Join-Path $env:USERPROFILE '.agents'
if (Test-Path $agentsRoot) {
    $agentsSkillsDir = Join-Path $agentsRoot 'skills'
    $agentsManaged = [System.Collections.Generic.List[string]]::new()

    if (Test-Path $geminiRoot) {
        Update-ManagedStateAndPrune -StateFile (Join-Path $agentsRoot '.ai-config-managed') -CurrentRelativePaths @() -BaseDir $agentsRoot
        Write-Host "[SKIP] Agent Skills (~/.agents/skills) omitido porque Antigravity ya carga migrated-settings/skills/ (sin duplicados)." -ForegroundColor DarkGray
    } else {
        if (-not $DryRun) {
            New-Item -ItemType Directory -Path $agentsSkillsDir -Force | Out-Null
        }

        foreach ($entry in $skills.GetEnumerator()) {
            $skillMdSrc = Join-Path $entry.Value 'SKILL.md'
            $skillRaw = if (Test-Path $skillMdSrc) { [System.IO.File]::ReadAllText($skillMdSrc, $utf8NoBom) } else { $null }
            if ($skillRaw -and -not (Test-TargetAllowed -Content $skillRaw -Target 'agents')) { continue }
            $dest = Join-Path $agentsSkillsDir $entry.Key
            $agentsManaged.Add("skills\$($entry.Key)")
            Backup-ExistingTarget -TargetPath $dest -Area 'agents' -RelativePath "skills\$($entry.Key)"
            Sync-DirectoryMirror -Source $entry.Value -Destination $dest
            if (-not $DryRun -and $skillRaw) {
                $formattedSkill = Format-MarkdownForTarget -Content $skillRaw -ItemName $entry.Key -Target 'agents'
                [System.IO.File]::WriteAllText((Join-Path $dest 'SKILL.md'), $formattedSkill, $utf8NoBom)
            }
        }

        Update-ManagedStateAndPrune -StateFile (Join-Path $agentsRoot '.ai-config-managed') -CurrentRelativePaths $agentsManaged.ToArray() -BaseDir $agentsRoot

        Write-Host "[OK] Agent Skills estandar sincronizado -> $agentsSkillsDir" -ForegroundColor Green
    }
} else {
    Write-Host "[SKIP] No se encontro $agentsRoot" -ForegroundColor Yellow
}

# --- Destino 4: Android Studio (~/.android-studio/skills) ---
$androidStudioRoot = Join-Path $env:USERPROFILE '.android-studio'
if (Test-Path $androidStudioRoot) {
    $androidStudioSkillsDir = Join-Path $androidStudioRoot 'skills'
    $androidStudioManaged = [System.Collections.Generic.List[string]]::new()

    if (-not $DryRun) {
        New-Item -ItemType Directory -Path $androidStudioSkillsDir -Force | Out-Null
    }

    foreach ($entry in $androidStudioSkills.GetEnumerator()) {
        $dest = Join-Path $androidStudioSkillsDir $entry.Key
        $androidStudioManaged.Add("skills\$($entry.Key)")
        Backup-ExistingTarget -TargetPath $dest -Area 'android-studio' -RelativePath "skills\$($entry.Key)"
        Sync-DirectoryMirror -Source $entry.Value -Destination $dest
    }

    Update-ManagedStateAndPrune -StateFile (Join-Path $androidStudioRoot '.ai-config-managed') -CurrentRelativePaths $androidStudioManaged.ToArray() -BaseDir $androidStudioRoot

    Write-Host "[OK] Android Studio sincronizado -> $androidStudioSkillsDir" -ForegroundColor Green
} else {
    Write-Host "[SKIP] No se encontro $androidStudioRoot" -ForegroundColor Yellow
}

# --- Destino 5: Gitignore global (fusion segura) ---
Sync-GlobalGitignore

if ($Backup -and -not $DryRun -and (Test-Path $backupRoot)) {
    Write-Host "[Backup] Copia guardada en -> $backupRoot" -ForegroundColor Cyan
}

if ($Push -and -not $DryRun -and $hasGit) {
    $ahead = (Invoke-Git -GitArgs @('rev-list', '--count', '@{u}..HEAD') -PassThruOutput | Select-Object -Last 1)
    if ($didCommit -or ($ahead -match '^\d+$' -and [int]$ahead -gt 0)) {
        Write-Host "[git] Subiendo cambios de ai-config a GitHub..." -ForegroundColor Cyan
        $code = Invoke-Git -GitArgs @('push')
        if ($code -ne 0) { throw "git push fallo con codigo $code." }
    } else {
        Write-Host "[git] Nada pendiente de subir a GitHub." -ForegroundColor Gray
    }
}

if (-not $DryRun -and -not [string]::IsNullOrWhiteSpace($localRemoteUrl)) {
    $syncMemoryScript = Join-Path $repoRoot 'scripts\sync-memory.ps1'
    if (Test-Path $syncMemoryScript) {
        & $syncMemoryScript
    }
}

if ($DryRun) {
    Write-Host "[DryRun] Simulacion completada sin escribir archivos." -ForegroundColor Magenta
}

} finally {
    if ($lockAcquired) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

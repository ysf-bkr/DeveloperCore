#Requires -Version 5.0
# DeveloperCore installer — Windows (PowerShell)
# Python varsa install.py, yoksa native PowerShell fallback (ConvertFrom-Json).

$ErrorActionPreference = "Stop"
$BundleDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = (Get-Location).Path

Write-Host "DeveloperCore installation starting - target: $ProjectDir"
Write-Host "Source package: $BundleDir"

$Python = $env:DEVELOPERCORE_PYTHON
if (-not $Python) {
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd) { $Python = $cmd.Source }
    else {
        $cmd = Get-Command py -ErrorAction SilentlyContinue
        if ($cmd) { $Python = $cmd.Source }
    }
}

if ($Python -and (Test-Path "$BundleDir\install.py")) {
    Write-Host "Using Python installer ($Python)"
    & $Python "$BundleDir\install.py" @args
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    exit 0
}

# ---- Python'suz native PowerShell fallback --------------------------------
Write-Host "Python not found - using native PowerShell fallback"

$RepoUrl = ""
$SourceDir = ""
$ListModels = $false
$SkipTE = $false
$ModelArgs = @()
for ($i = 0; $i -lt $args.Count; $i++) {
    switch ($args[$i]) {
        "--repo-url" { $RepoUrl = $args[++$i] }
        "--source" { $SourceDir = $args[++$i] }
        "--list-models" { $ListModels = $true }
        "--no-tokeneconomizer" { $SkipTE = $true }
        "--model" { $ModelArgs += $args[++$i] }
        default { throw "ERROR: unknown argument: $($args[$i])" }
    }
}

$GlobalCfg = "$env:USERPROFILE\.config\opencode\opencode.json"
if (-not (Test-Path $GlobalCfg)) { $GlobalCfg = "$env:USERPROFILE\.opencode\opencode.json" }

if ($ListModels) {
    if ($GlobalCfg -and (Test-Path $GlobalCfg)) {
        $g = Get-Content $GlobalCfg -Raw | ConvertFrom-Json
        foreach ($p in $g.providers.PSObject.Properties) {
            foreach ($m in $p.Value.models.PSObject.Properties) { Write-Output "$($p.Name)/$($m.Name)" }
        }
    }
    exit 0
}

$TmpClone = ""
$Bundle = $BundleDir
if ($RepoUrl) {
    $TmpClone = Join-Path $env:TEMP ("developercore-src-" + [guid]::NewGuid().ToString("N").Substring(0,8))
    Write-Host "  cloning: $RepoUrl"
    git clone --depth 1 $RepoUrl $TmpClone
    $Bundle = $TmpClone
} elseif ($SourceDir) {
    $Bundle = (Resolve-Path $SourceDir).Path
}

try {
    foreach ($d in @("agents","skills","instructions","templates")) {
        if (-not (Test-Path "$Bundle\$d")) { throw "ERROR: not a DeveloperCore bundle: $Bundle (missing $d)" }
    }
    if (-not (Test-Path "$Bundle\agents\developercore.md")) { throw "ERROR: no agents/developercore.md" }

    $markers = @("AGENTS.md","docs","apps","package.json","go.mod","Cargo.toml","requirements.txt","pyproject.toml","pom.xml","build.gradle","Gemfile")
    $hasMarker = $false
    foreach ($m in $markers) { if (Test-Path (Join-Path $ProjectDir $m)) { $hasMarker = $true; break } }
    if ($ProjectDir -eq $HOME -or -not $hasMarker) {
        Write-Host "  WARNING: target $ProjectDir has no project markers (or is the home directory); continue only if this is intentional."
    }

    $OC = "$ProjectDir\.opencode"
    New-Item -ItemType Directory -Force -Path "$OC\skills","$OC\instructions","$OC\templates","$OC\commands","$OC\scripts" | Out-Null

    $BackupRoot = "$OC\.backups"
    $Ts = Get-Date -Format "yyyyMMdd-HHmmss"
    function Backup-Dir([string]$Path) {
        # Same safety net as install.py's replace_dir: never destroy existing
        # content without a timestamped backup under .opencode\.backups\ so it
        # is never picked up by agent/skill/command discovery.
        if (-not (Test-Path $Path)) { return }
        if (-not (Get-ChildItem $Path -Force)) { Remove-Item $Path -Force; return }
        New-Item -ItemType Directory -Force -Path "$BackupRoot\$Ts" | Out-Null
        $leaf = Split-Path $Path -Leaf
        Move-Item $Path "$BackupRoot\$Ts\"
        Write-Host "  backed up: $leaf -> .backups\$Ts\$leaf"
    }

    Backup-Dir "$OC\agents"
    New-Item -ItemType Directory -Force -Path "$OC\agents" | Out-Null
    Copy-Item "$Bundle\agents\*.md" "$OC\agents\" -Force
    foreach ($s in (Get-ChildItem "$Bundle\skills" -Directory)) {
        $dst = "$OC\skills\$($s.Name)"
        Backup-Dir $dst
        Copy-Item $s.FullName $dst -Recurse -Force
    }
    Copy-Item "$Bundle\instructions\skill-auto.md" "$OC\instructions\skill-auto.md" -Force
    foreach ($d in @("templates","commands","scripts")) {
        if (Test-Path "$Bundle\$d") {
            $dst = "$OC\$d"
            Backup-Dir $dst
            Copy-Item "$Bundle\$d" $dst -Recurse -Force
        }
    }
    foreach ($legacy in @("dedecore.md","dededeveloper.md","dedetester.md")) {
        if (Test-Path "$OC\agents\$legacy") { Remove-Item "$OC\agents\$legacy" -Force; Write-Host "  removed legacy: $legacy" }
    }

    foreach ($item in $ModelArgs) {
        $parts = $item -split "=", 2
        $agent = $parts[0]; $spec = $parts[1]
        $map = @{ DeveloperCore="developercore.md"; Backend="backend.md"; Frontend="frontend.md"; Database="database.md"; Mobile="mobile.md"; Security="security.md"; Tester="tester.md" }
        if (-not $map.ContainsKey($agent)) { Write-Warning "unknown agent $agent"; continue }
        $f = "$OC\agents\$($map[$agent])"
        if (Test-Path $f) {
            # [System.IO.File] handles BOM-less UTF-8 correctly on PS 5.1;
            # Get-Content/Set-Content default to ANSI there and would corrupt
            # the UTF-8 agent files (em dashes etc.). WriteAllText = UTF-8 no BOM.
            $text = [System.IO.File]::ReadAllText($f)
            $text = $text -replace "(?m)^model:\s*\S+", "model: $spec"
            [System.IO.File]::WriteAllText($f, $text)
            Write-Host "  model set: $agent -> $spec"
        }
    }

    # JSON merge (native PowerShell)
    $cfgPath = "$ProjectDir\opencode.json"
    $target = @{}
    if (Test-Path $cfgPath) { $target = [System.IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json }
    if (-not $target.'$schema') { $target | Add-Member -NotePropertyName '$schema' -NotePropertyValue 'https://opencode.ai/config.json' -Force }
    $source = @{}
    if (Test-Path $GlobalCfg) { $source = [System.IO.File]::ReadAllText($GlobalCfg) | ConvertFrom-Json }
    if ($source.providers) {
        # Global providers form the base; the project's own provider entries win
        # wholesale (same semantics as install.py / install.sh — never silently
        # rewrite a project's provider config).
        $merged = [ordered]@{}
        foreach ($p in $source.providers.PSObject.Properties) { $merged[$p.Name] = $p.Value }
        if ($target.providers) {
            foreach ($p in $target.providers.PSObject.Properties) { $merged[$p.Name] = $p.Value }
        }
        $target | Add-Member -NotePropertyName providers -NotePropertyValue $merged -Force
    }
    $instr = ".opencode/instructions/skill-auto.md"
    $existing = @()
    if ($target.instructions) { $existing = @($target.instructions) }
    # drop stale skill-auto entries (old absolute paths), keep others
    $existing = @($existing | Where-Object { $_ -notmatch 'instructions[\\/]skill-auto\.md$' })
    if ($existing -notcontains $instr) { $existing += $instr }
    $target | Add-Member -NotePropertyName instructions -NotePropertyValue $existing -Force
    # Canonical /install command text — same wording as install.py / install.sh
    # (only the platform-specific fetch command differs; keep the three in sync).
    $fetchCmd = "curl -sL https://raw.githubusercontent.com/ysf-bkr/DeveloperCore/main/install.ps1 -o $env:TEMP\dc-install.ps1 && powershell -ExecutionPolicy Bypass -File $env:TEMP\dc-install.ps1"
    $template = @'
Install or refresh DeveloperCore in the current project. If the user gave a GitHub repository URL, pass it to the installer with `--repo-url <URL>`; otherwise use the local bundle. If no local bundle is available, fetch the installer: `%FETCH%` then run it. Then show the available models with `opencode models` and ask the user (with the `question` tool, all at once) which model each agent group should use: the verification chain (DeveloperCore + Tester — recommend the strongest available model) and the specialists (Backend/Frontend/Database/Mobile/Security — a balanced model is fine). Keep the defaults if the user accepts them. If models are chosen, rerun the installer with `--model <Agent>=<provider/model>` flags. Finish with `opencode service restart`, then give a short summary.
'@
    $cmd = [ordered]@{
        description = 'Install/refresh DeveloperCore in this project (accepts a GitHub repository URL)'
        template = $template.Replace('%FETCH%', $fetchCmd)
        agent = 'DeveloperCore'
    }
    $commands = @{}
    if ($target.commands) { $commands = $target.commands }
    $commands | Add-Member -NotePropertyName install -NotePropertyValue $cmd -Force
    $commands | Add-Member -NotePropertyName developercore -NotePropertyValue $cmd -Force
    $target | Add-Member -NotePropertyName commands -NotePropertyValue $commands -Force
    # UTF-8 WITHOUT BOM: Set-Content -Encoding UTF8 writes a BOM under Windows
    # PowerShell 5.1, and strict JSON parsers reject a BOM-prefixed file.
    [System.IO.File]::WriteAllText($cfgPath, (($target | ConvertTo-Json -Depth 100) + "`n"))

    Write-Host "DeveloperCore installation complete (PowerShell fallback): $ProjectDir"
    Write-Host "  agents: $((Get-ChildItem "$OC\agents").Name -join ' ')"
    Write-Host "  commands: /install, /developercore"

    # TokenEconomizer plugin (machine-wide, unless --no-tokeneconomizer)
    if (-not $SkipTE) {
        $TEClone = "$env:USERPROFILE\TokenEconomizer"
        if (-not (Test-Path $TEClone)) {
            Write-Host "  cloning TokenEconomizer: https://github.com/microsoft/TokenEconomizer.git"
            git clone https://github.com/microsoft/TokenEconomizer.git $TEClone 2>$null
        } else {
            git -C $TEClone pull --ff-only 2>$null
        }
        $TESrc = "$TEClone\plugin\opencode\tokeneconomizer.ts"
        if (Test-Path $TESrc) {
            $TEPlugins = "$env:USERPROFILE\.config\opencode\plugins"
            New-Item -ItemType Directory -Force -Path $TEPlugins | Out-Null
            $TEDst = "$TEPlugins\tokeneconomizer.ts"
            if (Test-Path $TEDst) { Remove-Item $TEDst -Force }
            # Windows symlinks need privileges; copy is the safe default
            Copy-Item $TESrc $TEDst -Force
            Write-Host "  tokeneconomizer: copied"
        } else {
            Write-Host "  WARNING: TokenEconomizer plugin file missing; skipped"
        }
    }
} finally {
    if ($TmpClone -and (Test-Path $TmpClone)) { Remove-Item $TmpClone -Recurse -Force }
}

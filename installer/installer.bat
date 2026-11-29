@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Godot Forge Installer
set "GODOT_FORGE_SELF=%~f0"
set "GODOT_FORGE_BOOTSTRAP_TEMP=%LOCALAPPDATA%\GodotForge\Temp"
if not defined LOCALAPPDATA set "GODOT_FORGE_BOOTSTRAP_TEMP=%PUBLIC%\GodotForge\Temp"
echo "%GODOT_FORGE_BOOTSTRAP_TEMP%" | findstr /I /C:"\OneDrive" >nul && set "GODOT_FORGE_BOOTSTRAP_TEMP=%PUBLIC%\GodotForge\Temp"
if not exist "%GODOT_FORGE_BOOTSTRAP_TEMP%" mkdir "%GODOT_FORGE_BOOTSTRAP_TEMP%" >nul 2>&1
set "TEMP=%GODOT_FORGE_BOOTSTRAP_TEMP%"
set "TMP=%GODOT_FORGE_BOOTSTRAP_TEMP%"
set "PSModuleAnalysisCachePath=%GODOT_FORGE_BOOTSTRAP_TEMP%\ModuleAnalysisCache"
if not exist "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" (
    echo Windows PowerShell 5.1 was not found. Godot Forge needs it to run the wizard.
    pause
    exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -Command "$ErrorActionPreference='Stop'; $raw=[IO.File]::ReadAllText($env:GODOT_FORGE_SELF); $marker='#___GODOT_FORGE_PS_BELOW___'; $i=$raw.LastIndexOf($marker); if($i -lt 0){throw 'The installer payload is missing or corrupted.'}; $code=$raw.Substring($i+$marker.Length); $safe=$env:LOCALAPPDATA; if(-not $safe -or $safe -match '(?i)\\OneDrive(?:\\|$)'){ if($env:PUBLIC -and $env:PUBLIC -notmatch '(?i)\\OneDrive(?:\\|$)'){ $safe=$env:PUBLIC } }; if(-not $safe){ throw 'No safe non-OneDrive temporary folder is available.' }; $dir=Join-Path $safe ('GodotForge\Temp\Bootstrap-' + [guid]::NewGuid().ToString('N')); [IO.Directory]::CreateDirectory($dir) | Out-Null; $ps=Join-Path $dir 'installer.ps1'; [IO.File]::WriteAllText($ps,$code,(New-Object System.Text.UTF8Encoding($false))); try { & $ps } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }"
set "GODOT_FORGE_EXIT=%ERRORLEVEL%"
if not "%GODOT_FORGE_EXIT%"=="0" (
    echo.
    echo The installer exited with code %GODOT_FORGE_EXIT%.
    pause
)
endlocal & exit /b %GODOT_FORGE_EXIT%
#___GODOT_FORGE_PS_BELOW___
param(
    [switch]$WorkerMode
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:AppName = 'Godot Forge'
$script:InstallerVersion = '1.1.0'
$script:SchemaVersion = 1
$script:DefaultSourceUrl = 'https://github.com/AonzOG/godot.git'
$script:DefaultUpstreamUrl = 'https://github.com/godotengine/godot.git'
$script:DefaultStartPort = 7007
$script:InstanceMarker = 'instance.json'
$script:MinFreeDiskBytes = 10GB
$script:RecommendedFreeDiskBytes = 20GB
$script:PythonVersion = '3.14.2'
$script:PythonZipUrl = 'https://www.python.org/ftp/python/3.14.2/python-3.14.2-embed-amd64.zip'
$script:PythonZipSha256 = 'f05e28d161c6b15af64a7cb7f08b4a22b3a6b03eee71baee24ea557b3bdd5798'
$script:SconsVersion = '4.11.1'
$script:SconsWheelUrl = 'https://files.pythonhosted.org/packages/8e/43/d6285848e893c19682c06e92679dc1a07d37ff7ea148747b1df681ec496c/scons-4.11.1-py3-none-any.whl'
$script:SconsWheelSha256 = '454cef364348053422696e3d2ecb4fa593c96a624f955842eaaea64f95c8d11d'

# Optional "Agent Sprite Forge skills" component. The component reuses this instance's
# pinned Python and portable Git; it adds only what the skills need: a copy of the
# interpreter that can hold numpy/Pillow/scipy away from the build environment, ffmpeg,
# the skills checkout and the five skill folders in a project.
$script:SpriteSkillsRepoUrl = 'https://github.com/0x0funky/agent-sprite-forge.git'
$script:SpriteSkillsRef = 'main'
$script:SpriteSkillsProjectName = 'sprite-project'
$script:SpriteSkillNames = @('generate2dsprite', 'video2dsprite', 'generate2dmap', 'generate2dmedia', 'codeart2d')
$script:FFmpegVersion = '9.0.2'
$script:FFmpegZipUrl = 'https://github.com/GyanD/codexffmpeg/releases/download/9.0.2/ffmpeg-9.0.2-essentials_build.zip'
$script:FFmpegZipSha256 = '60f467265b1e312373dbcd92200c2618a74850f98d3d078e94296bb3fa2047ba'
$script:PipVersion = '26.3'
$script:PipWheelUrl = 'https://files.pythonhosted.org/packages/07/25/ee8c38ae72d66b844ce8eb9711ba905dba21ca1a8a0c960057c41cd23337/pip-26.3-py3-none-any.whl'
$script:PipWheelSha256 = 'f3b60b20ffaadd4415ed7957212a38ac63fa4c5fa375bd0f4a797777940fad13'

$script:SafeBaseDir = $null
$script:OneDriveRoots = $null
$script:CurrentLogPath = $null
$script:EngineScriptPath = [string]$PSCommandPath


function Get-IsoNow {
    return (Get-Date).ToString('o')
}

function Get-LogTimestamp {
    return (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
}

function Get-FileTimestamp {
    return (Get-Date).ToString('yyyyMMdd-HHmmss')
}

function Get-Prop {
    param(
        [object]$Object,
        [string]$Name,
        [object]$Default = ''
    )

    if ($null -eq $Object) { return $Default }
    $prop = $Object.PSObject.Properties[$Name]
    if ($null -eq $prop) { return $Default }
    if ($null -eq $prop.Value) { return $Default }
    return $prop.Value
}

function Ensure-Directory {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    if (-not [IO.Directory]::Exists($Path)) {
        [void][IO.Directory]::CreateDirectory($Path)
    }
}

function Get-CanonicalPath {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $value = $Path.Trim()
    if ($value.Length -ge 2) {
        if (($value.StartsWith('"') -and $value.EndsWith('"')) -or
            ($value.StartsWith("'") -and $value.EndsWith("'"))) {
            $value = $value.Substring(1, $value.Length - 2).Trim()
        }
    }
    if ($value.Length -eq 0) { return '' }
    if ($value -match '[\x00-\x1F]') { return '' }
    try {
        $value = [Environment]::ExpandEnvironmentVariables($value)
        if (-not [IO.Path]::IsPathRooted($value)) { return '' }
        $full = [IO.Path]::GetFullPath($value)
        if ($full.Length -gt 3) {
            $full = $full.TrimEnd([char]'\')
        }
        return $full
    }
    catch {
        return ''
    }
}

function Get-ComparablePath {
    param([string]$Path)

    $canonical = Get-CanonicalPath $Path
    if ([string]::IsNullOrEmpty($canonical)) { return '' }
    return $canonical.ToUpperInvariant()
}

function Test-SamePath {
    param([string]$Left, [string]$Right)

    $a = Get-ComparablePath $Left
    $b = Get-ComparablePath $Right
    if ([string]::IsNullOrEmpty($a) -or [string]::IsNullOrEmpty($b)) { return $false }
    return $a.Equals($b, [StringComparison]::Ordinal)
}

function Test-PathInside {
    param([string]$Child, [string]$Parent)

    $c = Get-CanonicalPath $Child
    $p = Get-CanonicalPath $Parent
    if ([string]::IsNullOrEmpty($c) -or [string]::IsNullOrEmpty($p)) { return $false }
    if ($c.Length -le $p.Length) { return $false }
    return $c.StartsWith($p + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Test-PathInsideOrEqual {
    param([string]$Child, [string]$Parent)

    return (Test-SamePath $Child $Parent) -or (Test-PathInside $Child $Parent)
}

function Get-RelativePathForDisplay {
    param([string]$BasePath, [string]$FullPath)

    $base = Get-CanonicalPath $BasePath
    $full = Get-CanonicalPath $FullPath
    if ([string]::IsNullOrEmpty($base) -or [string]::IsNullOrEmpty($full)) { return $FullPath }
    if ($full.Equals($base, [StringComparison]::OrdinalIgnoreCase)) { return '.' }
    if ($full.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)) {
        return $full.Substring($base.Length + 1)
    }
    return $full
}

function Test-PathsOverlap {
    param([string]$Left, [string]$Right)

    return (Test-PathInsideOrEqual $Left $Right) -or (Test-PathInsideOrEqual $Right $Left)
}

function Test-IsDriveRoot {
    param([string]$Path)

    $c = Get-CanonicalPath $Path
    if ([string]::IsNullOrEmpty($c)) { return $false }
    if ($c -match '^[A-Za-z]:\\$') { return $true }
    if ($c -match '^\\\\[^\\]+\\[^\\]+$') { return $true }
    return $false
}

function Get-OneDriveRoots {
    if ($null -ne $script:OneDriveRoots) {
        return @($script:OneDriveRoots)
    }

    $roots = New-Object 'System.Collections.Generic.List[string]'
    $addRoot = {
        param([string]$Value)
        if ([string]::IsNullOrWhiteSpace($Value)) { return }
        $canonical = Get-CanonicalPath $Value
        if (-not [string]::IsNullOrEmpty($canonical)) {
            if (-not $roots.Contains($canonical)) { [void]$roots.Add($canonical) }
        }
    }

    foreach ($name in @('OneDrive', 'OneDriveConsumer', 'OneDriveCommercial')) {
        $value = [Environment]::GetEnvironmentVariable($name)
        if ($value) { & $addRoot $value }
    }

    if ($env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE -PathType Container)) {
        try {
            Get-ChildItem -LiteralPath $env:USERPROFILE -Directory -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'OneDrive*' } |
                ForEach-Object { & $addRoot $_.FullName }
        }
        catch { }
    }

    try {
        $accounts = 'HKCU:\Software\Microsoft\OneDrive\Accounts'
        if (Test-Path -LiteralPath $accounts) {
            Get-ChildItem -LiteralPath $accounts -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    $props = Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue
                    if ($props.UserFolder) { & $addRoot ([string]$props.UserFolder) }
                }
                catch { }
            }
        }
    }
    catch { }

    $script:OneDriveRoots = @($roots | Select-Object -Unique)
    return @($script:OneDriveRoots)
}

function Test-OneDrivePath {
    param([string]$Path)

    $canonical = Get-CanonicalPath $Path
    if ([string]::IsNullOrEmpty($canonical)) { return $false }
    foreach ($root in @(Get-OneDriveRoots)) {
        if (Test-PathInsideOrEqual $canonical $root) { return $true }
    }
    if ($canonical -match '(?i)\\OneDrive(?: - [^\\]+)?(?:\\|$)') { return $true }
    return $false
}

function Get-SafeBaseDirectory {
    if ($null -ne $script:SafeBaseDir) {
        return $script:SafeBaseDir
    }

    $local = $env:LOCALAPPDATA
    if ($local -and -not (Test-OneDrivePath $local)) {
        $script:SafeBaseDir = Join-Path $local 'GodotForge'
    }
    elseif ($env:PUBLIC -and -not (Test-OneDrivePath $env:PUBLIC)) {
        $script:SafeBaseDir = Join-Path $env:PUBLIC 'GodotForge'
    }
    else {
        throw 'No safe non-OneDrive folder is available for installer state. Set LOCALAPPDATA to a local folder and retry.'
    }
    return $script:SafeBaseDir
}

function Get-SafeTempDirectory {
    $path = Join-Path (Get-SafeBaseDirectory) 'Temp'
    Ensure-Directory $path
    if (Test-OneDrivePath $path) {
        throw 'The temporary directory resolved inside OneDrive. Choose a non-OneDrive LOCALAPPDATA.'
    }
    return $path
}

function Get-InstallerRegistryPath {
    return (Join-Path (Get-SafeBaseDirectory) 'instances.json')
}

function Write-Utf8NoBom {
    param(
        [string]$Path,
        [string]$Text
    )

    Ensure-Directory (Split-Path -Parent $Path)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($Path, $Text, $encoding)
}

function Write-AtomicText {
    param(
        [string]$Path,
        [string]$Text,
        [int]$Retries = 5
    )

    Ensure-Directory (Split-Path -Parent $Path)
    $tmp = "$Path.tmp.$PID"
    Write-Utf8NoBom -Path $tmp -Text $Text
    $attempt = 0
    while ($true) {
        try {
            if ([IO.File]::Exists($Path)) {
                [IO.File]::Replace($tmp, $Path, $null)
            }
            else {
                [IO.File]::Move($tmp, $Path)
            }
            return
        }
        catch {
            $attempt++
            if ($attempt -ge $Retries) {
                try {
                    if ([IO.File]::Exists($Path)) { [IO.File]::Delete($Path) }
                    [IO.File]::Move($tmp, $Path)
                    return
                }
                catch {
                    try { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } catch { }
                    throw
                }
            }
            Start-Sleep -Milliseconds (100 * $attempt)
        }
    }
}

function Get-FileSha256 {
    param([string]$Path)

    try {
        $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        if ($hash) { return $hash.ToLowerInvariant() }
    }
    catch { }
    # Get-FileHash lives in a module that can be missing when the installer is started from a
    # shell with a foreign PSModulePath (PowerShell 7, for example). certutil always exists.
    $certutil = Join-Path $env:SystemRoot 'System32\certutil.exe'
    if (Test-Path -LiteralPath $certutil -PathType Leaf) {
        $previousEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $lines = @(& $certutil -hashfile $Path SHA256 2>&1)
        }
        finally {
            $ErrorActionPreference = $previousEap
        }
        foreach ($line in $lines) {
            $text = ([string]$line).Trim() -replace '\s', ''
            if ($text -match '^[0-9a-fA-F]{64}$') { return $text.ToLowerInvariant() }
        }
    }
    throw "Could not compute a SHA-256 for $Path."
}

function Write-JsonFile {
    param(
        [string]$Path,
        [object]$Object,
        [int]$Depth = 10
    )

    $json = ConvertTo-Json -InputObject $Object -Depth $Depth
    Write-AtomicText -Path $Path -Text ($json + [Environment]::NewLine)
}

function Read-JsonFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        return ($raw | ConvertFrom-Json)
    }
    catch {
        return $null
    }
}

function Format-ByteSize {
    param([long]$Bytes)

    if ($Bytes -lt 0) { return 'unknown' }
    $units = @('B', 'KB', 'MB', 'GB', 'TB')
    $value = [double]$Bytes
    $index = 0
    while ($value -ge 1024 -and $index -lt ($units.Count - 1)) {
        $value = $value / 1024
        $index++
    }
    if ($index -eq 0) { return ('{0:N0} {1}' -f $value, $units[$index]) }
    return ('{0:N1} {1}' -f $value, $units[$index])
}

function Get-NearestExistingDirectory {
    param([string]$Path)

    $candidate = Get-CanonicalPath $Path
    if ([string]::IsNullOrEmpty($candidate)) { return '' }
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        $candidate = Split-Path -Parent $candidate
    }
    while (-not [string]::IsNullOrEmpty($candidate)) {
        if (Test-Path -LiteralPath $candidate -PathType Container) { return $candidate }
        $parent = Split-Path -Parent $candidate
        if ($parent -eq $candidate) { break }
        $candidate = $parent
    }
    return ''
}

function Get-FreeDiskBytes {
    param([string]$Path)

    try {
        $existing = Get-NearestExistingDirectory $Path
        if ([string]::IsNullOrEmpty($existing)) { return -1 }
        if ($existing.StartsWith('\\')) { return -1 }
        $drive = [IO.Path]::GetPathRoot($existing)
        $info = New-Object IO.DriveInfo($drive)
        if (-not $info.IsReady) { return -1 }
        return [long]$info.AvailableFreeSpace
    }
    catch {
        return -1
    }
}

function Test-DirectoryWritableAt {
    param([string]$Path)

    try {
        $candidate = Get-CanonicalPath $Path
        if ([string]::IsNullOrEmpty($candidate)) { return $false }
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $false }

        $testDir = Get-NearestExistingDirectory $candidate
        if ([string]::IsNullOrEmpty($testDir)) { return $false }
        if (Test-Path -LiteralPath $candidate -PathType Container) { $testDir = $candidate }

        $probe = Join-Path $testDir ('.godot-forge-write-test-' + [Guid]::NewGuid().ToString('N') + '.tmp')
        [IO.File]::WriteAllText($probe, 'test')
        [IO.File]::Delete($probe)
        return $true
    }
    catch {
        return $false
    }
}

function Get-RepoDisplayName {
    param([string]$Reference)

    $value = ([string]$Reference).Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { return 'Godot' }
    $value = $value.TrimEnd('/', '\')
    if ($value -match '(?i)\.zip$') { $value = $value.Substring(0, $value.Length - 4) }
    $value = $value -replace '(?i)\.git$', ''
    $leaf = ($value -split '[/\\:]')[-1]
    if ([string]::IsNullOrWhiteSpace($leaf)) { $leaf = 'Godot' }
    $leaf = ($leaf -replace '[^\w .\-]', '').Trim(' ', '.', '-')
    if ([string]::IsNullOrWhiteSpace($leaf)) { $leaf = 'Godot' }
    if ($leaf.Length -gt 48) { $leaf = $leaf.Substring(0, 48).Trim() }
    if ($leaf.Length -gt 0) {
        $leaf = $leaf.Substring(0, 1).ToUpperInvariant() + $leaf.Substring(1)
    }
    return $leaf
}

function Get-InstanceNameFromPath {
    param([string]$Path)

    $leaf = Split-Path -Leaf (Get-CanonicalPath $Path)
    if ([string]::IsNullOrWhiteSpace($leaf)) { return 'Godot' }
    $leaf = ($leaf -replace '[^\w .\-]', '').Trim(' ', '.', '-')
    if ([string]::IsNullOrWhiteSpace($leaf)) { return 'Godot' }
    return $leaf
}

function Get-RedactedReference {
    param([string]$Reference)

    if ([string]::IsNullOrWhiteSpace($Reference)) { return '' }
    $value = $Reference.Trim()
    $value = $value -replace '(?i)(\w+://)[^/@\s]+@', '$1***@'
    $value = $value -replace '\?.*$', '?***'
    return $value
}

function Test-RepositoryReference {
    param([string]$Value, [switch]$AllowLocalPath)

    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    $value = $Value.Trim()
    if ($value -match '[\x00-\x20\x7F]') { return $false }

    if ($AllowLocalPath) {
        $canonical = Get-CanonicalPath $value
        if (-not [string]::IsNullOrEmpty($canonical) -and (Test-Path -LiteralPath $canonical)) {
            return $true
        }
    }

    $uri = $null
    if ([Uri]::TryCreate($value, [UriKind]::Absolute, [ref]$uri)) {
        $scheme = $uri.Scheme.ToLowerInvariant()
        if ($scheme -in @('http', 'https', 'ssh', 'git', 'file')) { return $true }
    }

    if ($value -match '^[^\s@]+@[^\s:]+:[^\s]+$') { return $true }
    return $false
}

function Test-ImportedReference {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { return $true }
    $value = $Value.Trim()
    if ($value -match '[\x00-\x1F\x7F]') { return $false }

    $canonical = Get-CanonicalPath $value
    if (-not [string]::IsNullOrEmpty($canonical)) {
        if (Test-Path -LiteralPath $canonical -PathType Container) { return $true }
        if (Test-Path -LiteralPath $canonical -PathType Leaf) {
            return ($canonical -match '(?i)\.zip$')
        }
        return $true
    }

    if (Test-RepositoryReference $value) { return $true }
    return $false
}

function Test-BranchReference {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { return $true }
    $branch = $Value.Trim()
    if ($branch.Length -gt 200) { return $false }
    if ($branch.StartsWith('-')) { return $false }
    if ($branch -match '[\x00-\x20\x7F~^:?*\[\\]') { return $false }
    if ($branch -match '\.\.' -or $branch -match '//' -or $branch -match '@\{') { return $false }
    if ($branch.EndsWith('.') -or $branch.EndsWith('.lock') -or $branch.EndsWith('/')) { return $false }
    return $true
}

function Test-PortFree {
    param([int]$Port)

    if ($Port -lt 1 -or $Port -gt 65535) { return $false }
    $listener = $null
    try {
        $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
        $listener.Server.ExclusiveAddressUse = $true
        $listener.Start()
        return $true
    }
    catch {
        return $false
    }
    finally {
        if ($null -ne $listener) {
            try { $listener.Stop() } catch { }
        }
    }
}

function Find-FreePort {
    param(
        [int]$Start = 7007,
        [int[]]$Reserved = @(),
        [int]$MaxAttempts = 400
    )

    if ($Start -lt 1024) { $Start = 1024 }
    $last = [Math]::Min(65535, $Start + $MaxAttempts)
    for ($port = $Start; $port -le $last; $port++) {
        if ($Reserved -contains $port) { continue }
        if (Test-PortFree $port) { return $port }
    }
    throw 'Could not find a free TCP port. Close applications that use the candidate ports and try again.'
}

function Get-InstanceConfigPath {
    param([string]$InstallDir)
    return (Join-Path (Get-CanonicalPath $InstallDir) $script:InstanceMarker)
}

function Read-InstanceConfiguration {
    param([string]$InstallDir)

    $root = Get-CanonicalPath $InstallDir
    if ([string]::IsNullOrEmpty($root)) { return $null }
    $configPath = Join-Path $root $script:InstanceMarker
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { return $null }
    $config = Read-JsonFile $configPath
    if ($null -eq $config) { return $null }
    if ([string](Get-Prop $config 'managedBy' '') -ne $script:AppName) { return $null }
    if ([string](Get-Prop $config 'installDir' '') -eq '') { return $null }
    if (-not (Test-SamePath ([string](Get-Prop $config 'installDir' '')) $root)) { return $null }
    return $config
}

function Get-InstanceRegistry {
    $path = Get-InstallerRegistryPath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }
    try {
        $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
        $data = $raw | ConvertFrom-Json
        if ($null -eq $data) { return @() }
        if ($data.PSObject.Properties['entries']) { $data = $data.entries }
        return @($data)
    }
    catch {
        return @()
    }
}

function Save-InstanceRegistry {
    param([object[]]$Entries)

    if ($null -eq $Entries) { $Entries = @() }
    $path = Get-InstallerRegistryPath
    $json = ConvertTo-Json -InputObject @($Entries) -Depth 10
    if ([string]::IsNullOrWhiteSpace($json)) { $json = '[]' }
    Write-AtomicText -Path $path -Text ($json + [Environment]::NewLine)
}

function Update-InstanceRegistry {
    param(
        [object]$Config,
        [string]$Status = 'Installed'
    )

    try {
        $entries = @(Get-InstanceRegistry)
        $install = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
        if ([string]::IsNullOrEmpty($install)) { throw 'Install path is missing.' }
        $filtered = @($entries | Where-Object {
            -not (Test-SamePath ([string](Get-Prop $_ 'installDir' '')) $install)
        })
        $entry = [pscustomobject]@{
            managedBy = $script:AppName
            schema = $script:SchemaVersion
            instanceName = [string](Get-Prop $Config 'instanceName' (Get-InstanceNameFromPath $install))
            installDir = $install
            appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
            appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
            port = [int](Get-Prop $Config 'port' 7007)
            sourceUrl = [string](Get-Prop $Config 'sourceUrl' '')
            upstreamUrl = [string](Get-Prop $Config 'upstreamUrl' '')
            status = $Status
            updatedAt = Get-IsoNow
        }
        $filtered += $entry
        Save-InstanceRegistry -Entries $filtered
        return $true
    }
    catch {
        return $false
    }
}

function Remove-InstanceRegistryEntry {
    param([string]$InstallDir)

    try {
        $install = Get-CanonicalPath $InstallDir
        $entries = @(Get-InstanceRegistry)
        $filtered = @($entries | Where-Object {
            -not (Test-SamePath ([string](Get-Prop $_ 'installDir' '')) $install)
        })
        Save-InstanceRegistry -Entries $filtered
        return $true
    }
    catch {
        return $false
    }
}

function Get-ReservedPorts {
    param([string]$IgnoreInstallDir = '')

    $ports = New-Object 'System.Collections.Generic.List[int]'
    foreach ($entry in @(Get-InstanceRegistry)) {
        if ($IgnoreInstallDir -and (Test-SamePath ([string](Get-Prop $entry 'installDir' '')) $IgnoreInstallDir)) {
            continue
        }
        $port = 0
        if ([int]::TryParse([string](Get-Prop $entry 'port' 0), [ref]$port)) {
            if ($port -gt 0 -and -not $ports.Contains($port)) { [void]$ports.Add($port) }
        }
    }
    return @($ports)
}

function Get-RegistryConflicts {
    param(
        [object]$Config,
        [switch]$IgnoreOwnInstall
    )

    $messages = New-Object 'System.Collections.Generic.List[string]'
    $install = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
    $appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
    $port = [int](Get-Prop $Config 'port' 0)

    foreach ($entry in @(Get-InstanceRegistry)) {
        $entryInstall = [string](Get-Prop $entry 'installDir' '')
        $isOwn = Test-SamePath $entryInstall $install
        if ($isOwn -and $IgnoreOwnInstall) { continue }
        if ($isOwn) {
            [void]$messages.Add('This install path is already registered. Use Repair or Uninstall for that instance.')
            continue
        }
        if ($appHome -and (Test-SamePath ([string](Get-Prop $entry 'appHome' '')) $appHome)) {
            [void]$messages.Add("The App Home is already used by the instance at '$entryInstall'.")
        }
        if ($appData -and (Test-SamePath ([string](Get-Prop $entry 'appData' '')) $appData)) {
            [void]$messages.Add("The AppData folder is already used by the instance at '$entryInstall'.")
        }
        $entryPort = 0
        if ([int]::TryParse([string](Get-Prop $entry 'port' 0), [ref]$entryPort) -and $port -gt 0 -and $entryPort -eq $port) {
            [void]$messages.Add("Port $port is already reserved by the instance at '$entryInstall'.")
        }
    }
    return @($messages)
}

function New-DefaultConfiguration {
    $name = Get-RepoDisplayName $script:DefaultSourceUrl
    $install = "C:\$name"
    $appHome = Join-Path $env:USERPROFILE $name
    $appData = Join-Path (Join-Path $env:LOCALAPPDATA 'Godot') $name

    $port = 7007
    try {
        $port = Find-FreePort -Start $script:DefaultStartPort -Reserved @(Get-ReservedPorts)
    }
    catch { }

    return [pscustomobject]@{
        managedBy = $script:AppName
        schema = $script:SchemaVersion
        action = 'Install'
        instanceName = $name
        installDir = $install
        appHome = $appHome
        appData = $appData
        port = [int]$port
        sourceUrl = $script:DefaultSourceUrl
        upstreamUrl = $script:DefaultUpstreamUrl
        importedSource = ''
        branch = ''
        spriteSkills = $false
        spriteProject = Join-Path $appHome 'sprite-project'
        installerSelf = [string]$env:GODOT_FORGE_SELF
        status = 'Planned'
        createdAt = Get-IsoNow
        updatedAt = Get-IsoNow
    }
}

function Test-InstallerConfiguration {
    param(
        [object]$Config,
        [ValidateSet('Install', 'Repair', 'Uninstall')]
        [string]$Action = 'Install',
        [switch]$IgnoreRegistry
    )

    $errors = New-Object 'System.Collections.Generic.List[string]'
    $warnings = New-Object 'System.Collections.Generic.List[string]'

    if ($null -eq $Config) {
        [void]$errors.Add('Configuration is missing.')
        return [pscustomobject]@{ Errors = @($errors); Warnings = @($warnings) }
    }

    $install = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
    $appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
    $port = 0

    if ([string]::IsNullOrEmpty($install)) {
        [void]$errors.Add('Choose a valid absolute install directory.')
    }
    else {
        if (Test-IsDriveRoot $install) {
            [void]$errors.Add('The install directory cannot be a drive or network share root.')
        }
        foreach ($protected in @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData)) {
            if ($protected -and (Test-PathInsideOrEqual $install $protected)) {
                [void]$errors.Add("The install directory cannot be inside the protected Windows folder '$protected'.")
                break
            }
        }
        if (Test-OneDrivePath $install) {
            [void]$errors.Add('The install directory is inside OneDrive. Choose a local folder outside OneDrive.')
        }
        if ($install.StartsWith('\\')) {
            [void]$warnings.Add('The install directory is a network path. Builds are much slower and less reliable over a network.')
        }
        if ($install.Length -gt 90) {
            [void]$warnings.Add('The install path is long. Use a shorter path (ideally under 90 characters) to avoid Windows path-limit build failures.')
        }
        if ($install -match '\s') {
            [void]$warnings.Add('The install path contains spaces. They are supported, but a short path without spaces is more reliable for native builds.')
        }
        if ($install -match '[^\x00-\x7F]') {
            [void]$warnings.Add('The install path contains non-ASCII characters. Some native build tools handle these poorly.')
        }
        if ($Action -ne 'Uninstall' -and -not (Test-DirectoryWritableAt $install)) {
            [void]$errors.Add('The install directory is not writable by this account. Choose another folder or run the installer as an administrator.')
        }
    }

    if ([string]::IsNullOrEmpty($appHome)) {
        [void]$errors.Add('Choose a valid App Home folder under your user profile.')
    }
    else {
        $userProfileRoot = Get-CanonicalPath $env:USERPROFILE
        if (-not (Test-PathInside $appHome $userProfileRoot)) {
            [void]$errors.Add("The App Home must be a subfolder of your user profile ($userProfileRoot).")
        }
        if ((Test-PathInsideOrEqual $appHome ([string]$env:LOCALAPPDATA)) -or
            (Test-PathInsideOrEqual $appHome ([string]$env:APPDATA))) {
            [void]$errors.Add('The App Home must not be inside AppData. Choose a normal folder under your user profile.')
        }
        if (Test-OneDrivePath $appHome) {
            [void]$errors.Add('The App Home is inside OneDrive. Choose a local folder outside OneDrive.')
        }
        if (Test-Path -LiteralPath $appHome -PathType Leaf) {
            [void]$errors.Add('The App Home path is a file, not a folder.')
        }
    }

    # Optional Agent Sprite Forge component. Only the destination is validated here; the
    # toolchain it reuses is checked by the worker when the component actually runs.
    if ([bool](Get-Prop $Config 'spriteSkills' $false) -and $Action -ne 'Uninstall') {
        $spriteProject = Get-CanonicalPath ([string](Get-Prop $Config 'spriteProject' ''))
        if ([string]::IsNullOrEmpty($spriteProject)) {
            [void]$errors.Add('Choose a folder for the Agent Sprite Forge skills project.')
        }
        else {
            if (Test-IsDriveRoot $spriteProject) {
                [void]$errors.Add('The sprite project folder cannot be a drive or network share root.')
            }
            if ($install -and (Test-SamePath $spriteProject $install)) {
                [void]$errors.Add('The sprite project folder must differ from the install directory.')
            }
            if (Test-OneDrivePath $spriteProject) {
                [void]$errors.Add('The sprite project folder is inside OneDrive. Choose a local folder outside OneDrive.')
            }
            if (Test-Path -LiteralPath $spriteProject -PathType Leaf) {
                [void]$errors.Add('The sprite project path is a file, not a folder.')
            }
        }
    }

    if ([string]::IsNullOrEmpty($appData)) {
        [void]$errors.Add('Choose a valid per-instance AppData folder under LocalAppData.')
    }    else {
        $local = Get-CanonicalPath $env:LOCALAPPDATA
        if (-not (Test-PathInside $appData $local)) {
            [void]$errors.Add("The AppData folder must be a subfolder of LocalAppData ($local).")
        }
        if (Test-OneDrivePath $appData) {
            [void]$errors.Add('The AppData folder is inside OneDrive. Choose a local folder outside OneDrive.')
        }
        if (Test-Path -LiteralPath $appData -PathType Leaf) {
            [void]$errors.Add('The AppData path is a file, not a folder.')
        }
    }

    if ($install -and $appHome -and (Test-PathsOverlap $install $appHome)) {
        [void]$errors.Add('The install directory and App Home must be separate, non-overlapping folders.')
    }
    if ($install -and $appData -and (Test-PathsOverlap $install $appData)) {
        [void]$errors.Add('The install directory and AppData folder must be separate, non-overlapping folders.')
    }
    if ($appHome -and $appData -and (Test-PathsOverlap $appHome $appData)) {
        [void]$errors.Add('The App Home and AppData folder must be separate, non-overlapping folders.')
    }

    if ($Action -ne 'Uninstall') {
        if ($appHome -and -not (Test-DirectoryWritableAt $appHome)) {
            [void]$errors.Add('The App Home is not writable by this account.')
        }
        if ($appData -and -not (Test-DirectoryWritableAt $appData)) {
            [void]$errors.Add('The AppData folder is not writable by this account.')
        }
    }

    $portValue = Get-Prop $Config 'port' 0
    if (-not [int]::TryParse([string]$portValue, [ref]$port) -or $port -lt 1024 -or $port -gt 65535) {
        [void]$errors.Add('Choose a debug port between 1024 and 65535.')
    }
    elseif ($Action -ne 'Uninstall' -and -not (Test-PortFree $port)) {
        [void]$errors.Add("Port $port is currently in use. Use Auto-detect to choose a free port.")
    }

    if ($Action -ne 'Uninstall') {
        $upstream = [string](Get-Prop $Config 'upstreamUrl' '')
        $source = [string](Get-Prop $Config 'sourceUrl' '')
        $imported = [string](Get-Prop $Config 'importedSource' '')
        $branch = [string](Get-Prop $Config 'branch' '')

        if (-not (Test-RepositoryReference $upstream)) {
            [void]$errors.Add('Enter a valid upstream Git repository URL (https://, ssh://, git://, file://, or user@host:path).')
        }
        if ([string]::IsNullOrWhiteSpace($imported)) {
            if (-not (Test-RepositoryReference $source)) {
                [void]$errors.Add('Enter a valid fork Git repository URL, or choose an imported repository or .zip archive.')
            }
        }
        elseif (-not (Test-ImportedReference $imported)) {
            [void]$errors.Add('The imported repository must be an existing folder, a .zip archive, or a Git URL.')
        }
        else {
            $importedPath = Get-CanonicalPath $imported
            if (-not [string]::IsNullOrEmpty($importedPath) -and
                ((Test-PathsOverlap $importedPath $install) -or
                 (Test-PathsOverlap $importedPath $appHome) -or
                 (Test-PathsOverlap $importedPath $appData))) {
                [void]$errors.Add('The imported local repository must not overlap the install directory, App Home, or AppData folder.')
            }
        }
        if (-not (Test-BranchReference $branch)) {
            [void]$errors.Add('The branch or tag contains characters that Git does not allow.')
        }
    }

    $existing = $null
    if ($install) { $existing = Read-InstanceConfiguration $install }

    if ($Action -eq 'Install') {
        if ($null -ne $existing) {
            [void]$errors.Add('This folder is already a managed Godot Forge instance. Use Repair instead, or choose a different install directory.')
        }
        elseif ($install -and (Test-Path -LiteralPath $install -PathType Container)) {
            $children = @(Get-ChildItem -LiteralPath $install -Force -ErrorAction SilentlyContinue)
            if ($children.Count -gt 0) {
                [void]$errors.Add('The install directory is not empty. Choose an empty folder so the installer never overwrites existing files.')
            }
        }
        elseif ($install -and (Test-Path -LiteralPath $install -PathType Leaf)) {
            [void]$errors.Add('The install directory points to a file.')
        }

        if ($appHome -and (Test-Path -LiteralPath $appHome -PathType Container)) {
            $homeMarker = Join-Path $appHome '.godot-forge\instance.json'
            if (Test-Path -LiteralPath $homeMarker -PathType Leaf) {
                $homeConfig = Read-JsonFile $homeMarker
                if ($homeConfig -and -not (Test-SamePath ([string](Get-Prop $homeConfig 'installDir' '')) $install)) {
                    [void]$errors.Add('The selected App Home belongs to a different managed instance. Choose a different App Home.')
                }
            }
        }

        if ($appData -and (Test-Path -LiteralPath $appData -PathType Container)) {
            $dataMarker = Join-Path $appData '.godot-forge-instance.json'
            if (Test-Path -LiteralPath $dataMarker -PathType Leaf) {
                $dataConfig = Read-JsonFile $dataMarker
                if ($dataConfig -and -not (Test-SamePath ([string](Get-Prop $dataConfig 'installDir' '')) $install)) {
                    [void]$errors.Add('The selected AppData folder belongs to a different managed instance. Choose a different AppData folder.')
                }
            }
            else {
                $children = @(Get-ChildItem -LiteralPath $appData -Force -ErrorAction SilentlyContinue)
                if ($children.Count -gt 0) {
                    [void]$errors.Add('The selected AppData folder is not empty and was not created by Godot Forge. Choose a new dedicated folder.')
                }
            }
        }
    }
    elseif ($Action -in @('Repair', 'Uninstall')) {
        if ($null -eq $existing) {
            [void]$errors.Add('No managed instance was found. Choose the folder that contains the Godot Forge instance.json file.')
        }
        else {
            $savedInstall = [string](Get-Prop $existing 'installDir' '')
            if (-not (Test-SamePath $savedInstall $install)) {
                [void]$errors.Add('The selected install directory does not match its instance.json.')
            }
            if ($appHome -and -not (Test-SamePath ([string](Get-Prop $existing 'appHome' '')) $appHome)) {
                [void]$errors.Add('The App Home does not match the saved configuration. Use the original paths for repair or uninstall.')
            }
            if ($appData -and -not (Test-SamePath ([string](Get-Prop $existing 'appData' '')) $appData)) {
                [void]$errors.Add('The AppData folder does not match the saved configuration. Use the original paths for repair or uninstall.')
            }
        }
    }

    if (-not $IgnoreRegistry -and $Action -in @('Install', 'Repair')) {
        foreach ($conflict in @(Get-RegistryConflicts -Config $Config -IgnoreOwnInstall:($Action -eq 'Repair'))) {
            [void]$errors.Add($conflict)
        }
    }

    if ($Action -in @('Install', 'Repair') -and $install) {
        $free = Get-FreeDiskBytes $install
        if ($free -ge 0) {
            if ($free -lt $script:MinFreeDiskBytes) {
                [void]$errors.Add("Only $(Format-ByteSize $free) is free on the install volume. At least $(Format-ByteSize $script:MinFreeDiskBytes) is required.")
            }
            elseif ($free -lt $script:RecommendedFreeDiskBytes) {
                [void]$warnings.Add("Only $(Format-ByteSize $free) is free. $(Format-ByteSize $script:RecommendedFreeDiskBytes) is recommended for the source, portable toolchain, and build output.")
            }
        }
    }

    return [pscustomobject]@{
        Errors = @($errors)
        Warnings = @($warnings)
    }
}


$script:WorkerContext = @{
    Job = $null
    Config = $null
    Writer = $null
    LogPath = ''
    StatusPath = ''
    ResultPath = ''
    Result = $null
    CurrentPercent = 0
}

function Initialize-WorkerLogging {
    param(
        [string]$LogPath,
        [string]$StatusPath,
        [string]$ResultPath
    )

    Ensure-Directory (Split-Path -Parent $LogPath)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    $stream = New-Object IO.FileStream($LogPath, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    $writer = New-Object IO.StreamWriter($stream, $encoding)
    $writer.AutoFlush = $true
    $script:WorkerContext.Writer = $writer
    $script:WorkerContext.LogPath = $LogPath
    $script:WorkerContext.StatusPath = $StatusPath
    $script:WorkerContext.ResultPath = $ResultPath
    $script:CurrentLogPath = $LogPath
}

function Close-WorkerLogging {
    if ($null -ne $script:WorkerContext.Writer) {
        try { $script:WorkerContext.Writer.Flush() } catch { }
        try { $script:WorkerContext.Writer.Dispose() } catch { }
        $script:WorkerContext.Writer = $null
    }
}

function Write-WorkerLog {
    param(
        [object]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR', 'DEBUG')]
        [string]$Level = 'INFO'
    )

    if ($null -eq $script:WorkerContext.Writer) { return }
    $text = [string]$Message
    if ($null -eq $text) { return }
    foreach ($line in ($text -split "`r?`n")) {
        if ($line.Length -eq 0) { continue }
        try {
            $script:WorkerContext.Writer.WriteLine(('[{0}] [{1}] {2}' -f (Get-LogTimestamp), $Level, $line))
        }
        catch { }
    }
}

function Write-WorkerStatus {
    param(
        [ValidateSet('starting', 'running', 'success', 'failed', 'cancelled')]
        [string]$State,
        [int]$Percent,
        [string]$Stage,
        [string]$Message = ''
    )

    if ([string]::IsNullOrWhiteSpace($script:WorkerContext.StatusPath)) { return }
    $Percent = [Math]::Max(0, [Math]::Min(100, $Percent))
    if ($Percent -gt $script:WorkerContext.CurrentPercent) {
        $script:WorkerContext.CurrentPercent = $Percent
    }
    $obj = [pscustomobject]@{
        managedBy = $script:AppName
        state = $State
        percent = $Percent
        stage = $Stage
        message = $Message
        pid = $PID
        updatedAt = Get-IsoNow
    }
    try { Write-JsonFile -Path $script:WorkerContext.StatusPath -Object $obj } catch { }
}

function Set-WorkerResult {
    param([object]$ResultObject)

    $script:WorkerContext.Result = $ResultObject
}

function Write-WorkerResult {
    param([object]$ResultObject)

    if ([string]::IsNullOrWhiteSpace($script:WorkerContext.ResultPath)) { return }
    try { Write-JsonFile -Path $script:WorkerContext.ResultPath -Object $ResultObject } catch { }
}

function Invoke-LoggedNative {
    param(
        [string]$FilePath,
        [string[]]$Arguments = @(),
        [string]$WorkingDirectory = '',
        [string]$Label = '',
        [switch]$AllowFailure
    )

    if ($Label) { Write-WorkerLog $Label }
    $previousLocation = $null
    $previousEap = $ErrorActionPreference
    try {
        if ($WorkingDirectory) {
            $previousLocation = Get-Location
            Set-Location -LiteralPath $WorkingDirectory
        }

        $ErrorActionPreference = 'Continue'
        & $FilePath @Arguments 2>&1 | ForEach-Object {
            $line = ''
            if ($_ -is [System.Management.Automation.ErrorRecord]) {
                $line = $_.Exception.Message
            }
            else {
                $line = [string]$_
            }
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                Write-WorkerLog $line.TrimEnd()
            }
        }
        $exitCode = $LASTEXITCODE
        if ($null -eq $exitCode) { $exitCode = 0 }
    }
    catch {
        if (-not $AllowFailure) { throw }
        Write-WorkerLog $_.Exception.Message 'WARN'
        $exitCode = -1
    }
    finally {
        $ErrorActionPreference = $previousEap
        if ($null -ne $previousLocation) {
            try { Set-Location -LiteralPath $previousLocation } catch { }
        }
    }

    if ($exitCode -ne 0 -and -not $AllowFailure) {
        throw "$Label failed with exit code $exitCode. Review the log above for details."
    }
    return $exitCode
}

function Invoke-DownloadFile {
    param(
        [string]$Url,
        [string]$Destination,
        [string]$Label,
        [string]$ExpectedSha256 = ''
    )

    Ensure-Directory (Split-Path -Parent $Destination)
    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        if ($ExpectedSha256) {
            $existingHash = (Get-FileSha256 -Path $Destination)
            if ($existingHash.Equals($ExpectedSha256, [StringComparison]::OrdinalIgnoreCase)) {
                Write-WorkerLog "Using verified cached download: $(Split-Path -Leaf $Destination)"
                return
            }
            Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue
        }
        else {
            Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue
        }
    }

    $partial = "$Destination.part"
    if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue }
    Write-WorkerLog "Downloading $Label from $(Get-RedactedReference $Url)"

    $downloaded = $false
    $curlError = ''
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if ($null -ne $curl) {
        $curlArgs = @(
            '--location', '--fail', '--retry', '3', '--retry-delay', '2',
            '--silent', '--show-error', '--user-agent', ($script:AppName + '/' + $script:InstallerVersion),
            '--output', $partial, $Url
        )
        $previousEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $curl.Source @curlArgs 2>&1 | ForEach-Object {
                $line = [string]$_
                if (-not [string]::IsNullOrWhiteSpace($line)) { Write-WorkerLog $line.Trim() 'WARN' }
            }
            $code = $LASTEXITCODE
        }
        finally {
            $ErrorActionPreference = $previousEap
        }
        if ($code -eq 0 -and (Test-Path -LiteralPath $partial -PathType Leaf) -and (Get-Item -LiteralPath $partial).Length -gt 0) {
            $downloaded = $true
        }
        else {
            $curlError = "curl exit code $code"
            Write-WorkerLog "curl could not download $Label; trying the PowerShell web client." 'WARN'
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        }
    }

    if (-not $downloaded) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $Url -OutFile $partial -UseBasicParsing -Headers @{ 'User-Agent' = ($script:AppName + '/' + $script:InstallerVersion) }
        }
        catch {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            $iwrError = $_.Exception.Message
            if ($curlError) {
                throw "Download failed for ${Label}. $curlError; web client: $iwrError"
            }
            throw "Download failed for ${Label}. $iwrError"
        }
    }

    if (-not (Test-Path -LiteralPath $partial -PathType Leaf)) {
        throw "Download failed for ${Label}: no file was written."
    }
    $size = (Get-Item -LiteralPath $partial).Length
    if ($size -le 0) {
        Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        throw "Download failed for ${Label}: the file is empty."
    }

    if ($ExpectedSha256) {
        $hash = (Get-FileSha256 -Path $partial)
        if (-not $hash.Equals($ExpectedSha256, [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
            throw "Checksum verification failed for $Label. Expected $ExpectedSha256 but got $hash."
        }
        Write-WorkerLog "Checksum verified: $(Split-Path -Leaf $Destination)"
    }

    Move-Item -LiteralPath $partial -Destination $Destination -Force
    Write-WorkerLog "Downloaded $Label ($(Format-ByteSize $size))."
}

function Get-GitHubReleaseInfo {
    param([string]$Repository)

    $url = "https://api.github.com/repos/$Repository/releases/latest"
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if ($null -ne $curl) {
        $rawLines = & $curl.Source --location --fail --silent --show-error --user-agent ($script:AppName + '/' + $script:InstallerVersion) -H 'Accept: application/vnd.github+json' $url 2>$null
        if ($LASTEXITCODE -ne 0) { throw "GitHub API request failed for $Repository." }
        $raw = ($rawLines -join "`n")
        return ($raw | ConvertFrom-Json)
    }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    return Invoke-RestMethod -Uri $url -Headers @{
        'User-Agent' = ($script:AppName + '/' + $script:InstallerVersion)
        'Accept' = 'application/vnd.github+json'
    }
}

function Get-ReleaseAssetSha256 {
    param([object]$Asset)

    $digest = [string](Get-Prop $Asset 'digest' '')
    if ($digest -match '^sha256:(?<hash>[0-9a-fA-F]{64})$') {
        return $Matches['hash']
    }
    return ''
}

function Expand-ZipSafe {
    param(
        [string]$ArchivePath,
        [string]$DestinationPath
    )

    Add-Type -AssemblyName System.IO.Compression.FileSystem | Out-Null
    Ensure-Directory $DestinationPath
    $destination = [IO.Path]::GetFullPath($DestinationPath).TrimEnd([char]'\')
    $prefix = $destination + '\'
    $zip = $null
    try {
        $zip = [IO.Compression.ZipFile]::OpenRead($ArchivePath)
        foreach ($entry in $zip.Entries) {
            $relative = $entry.FullName.Replace('\', '/')
            if ([string]::IsNullOrWhiteSpace($relative)) { continue }
            $target = [IO.Path]::GetFullPath((Join-Path $destination ($relative.Replace('/', '\'))))
            if (-not ($target.Equals($destination, [StringComparison]::OrdinalIgnoreCase) -or
                       $target.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase))) {
                throw "Archive entry escapes the destination: $($entry.FullName)"
            }
            if ($entry.Name -eq '' -or $relative.EndsWith('/')) {
                Ensure-Directory $target
                continue
            }
            Ensure-Directory (Split-Path -Parent $target)
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
        }
    }
    finally {
        if ($null -ne $zip) { $zip.Dispose() }
    }
}

function Expand-ZipTrusted {
    param(
        [string]$ArchivePath,
        [string]$DestinationPath,
        [string]$Label = ''
    )

    if ($Label) { Write-WorkerLog "Extracting $Label" }
    Ensure-Directory $DestinationPath
    Expand-Archive -LiteralPath $ArchivePath -DestinationPath $DestinationPath -Force
}

function Add-PathPrefix {
    param([string]$Directory)

    if ([string]::IsNullOrWhiteSpace($Directory)) { return }
    $parts = @($Directory) + @($env:Path -split ';' | Where-Object { $_ })
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $result = New-Object 'System.Collections.Generic.List[string]'
    foreach ($part in $parts) {
        if ($seen.Add($part)) { [void]$result.Add($part) }
    }
    $env:Path = ($result -join ';')
}

function Set-GitEnvironment {
    param([string]$InstallRoot)

    $tools = Join-Path $InstallRoot 'tools'
    $homeDir = Join-Path $tools 'home'
    Ensure-Directory $homeDir
    $gitConfig = Join-Path $tools 'gitconfig'
    if (-not (Test-Path -LiteralPath $gitConfig -PathType Leaf)) {
        Write-Utf8NoBom -Path $gitConfig -Text "[core]`r`n    longpaths = true`r`n[init]`r`n    defaultBranch = master`r`n"
    }
    $env:HOME = $homeDir
    $env:GIT_CONFIG_GLOBAL = $gitConfig
    $env:GIT_CONFIG_NOSYSTEM = '1'
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GCM_INTERACTIVE = 'never'
}

function Ensure-Git {
    param([string]$InstallRoot)

    $systemGit = Get-Command 'git.exe' -ErrorAction SilentlyContinue
    if ($null -eq $systemGit) { $systemGit = Get-Command 'git' -ErrorAction SilentlyContinue }
    if ($null -ne $systemGit) {
        $gitExe = $systemGit.Source
        $gitVersionOut = @(& $gitExe --version 2>&1)
        $gitVersionCode = $LASTEXITCODE
        $version = if ($gitVersionOut.Count -gt 0) { [string]$gitVersionOut[0] } else { 'git version unknown' }
        if ($gitVersionCode -eq 0) {
            Write-WorkerLog "Using existing Git: $version"
            return [pscustomobject]@{
                Exe = $gitExe
                Directory = Split-Path -Parent $gitExe
                Portable = $false
                Version = [string]$version
            }
        }
        Write-WorkerLog "The Git found on PATH is not usable: $version" 'WARN'
    }

    Write-WorkerLog 'Git was not found or is not usable. Installing MinGit inside the install directory.'
    $tools = Join-Path $InstallRoot 'tools'
    $downloads = Join-Path $tools 'downloads'
    $gitDir = Join-Path $tools 'git'
    Ensure-Directory $downloads

    $fallbackUrl = 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.1/MinGit-2.56.1-64-bit.zip'
    $fallbackSha = '4a92850b6e917da4fd010669b614b55dccf5b0ec333a534cc4be4700dfefdafd'
    $url = $fallbackUrl
    $sha = $fallbackSha
    try {
        $release = Get-GitHubReleaseInfo 'git-for-windows/git'
        $asset = @($release.assets | Where-Object {
            $_.name -match '^MinGit-[0-9].*-64-bit\.zip$' -and $_.name -notmatch 'busybox'
        } | Select-Object -First 1)
        if ($asset.Count -gt 0) {
            $url = [string]$asset[0].browser_download_url
            $digest = Get-ReleaseAssetSha256 $asset[0]
            $sha = if ($digest) { $digest } else { '' }
            Write-WorkerLog "Selected MinGit asset: $($asset[0].name)"
        }
    }
    catch {
        Write-WorkerLog ("Could not query the latest MinGit release; using the pinned fallback. " + $_.Exception.Message) 'WARN'
    }

    $archive = Join-Path $downloads 'MinGit.zip'
    Invoke-DownloadFile -Url $url -Destination $archive -Label 'portable Git (MinGit)' -ExpectedSha256 $sha
    if (Test-Path -LiteralPath $gitDir) { Remove-Item -LiteralPath $gitDir -Recurse -Force }
    Expand-ZipTrusted -ArchivePath $archive -DestinationPath $gitDir -Label 'portable Git'
    $gitExe = Join-Path $gitDir 'cmd\git.exe'
    if (-not (Test-Path -LiteralPath $gitExe -PathType Leaf)) {
        $found = Get-ChildItem -LiteralPath $gitDir -Filter 'git.exe' -Recurse -File | Where-Object { $_.DirectoryName -like '*\cmd' } | Select-Object -First 1
        if ($null -eq $found) { throw 'Portable Git was extracted, but git.exe could not be found.' }
        $gitExe = $found.FullName
    }
    Add-PathPrefix (Split-Path -Parent $gitExe)
    $gitVersionOut = @(& $gitExe --version 2>&1)
    $version = if ($gitVersionOut.Count -gt 0) { [string]$gitVersionOut[0] } else { 'git version unknown' }
    Write-WorkerLog "Portable Git installed: $version"
    return [pscustomobject]@{
        Exe = $gitExe
        Directory = Split-Path -Parent $gitExe
        Portable = $true
        Version = [string]$version
    }
}

function Ensure-PortablePython {
    param([string]$InstallRoot)

    $tools = Join-Path $InstallRoot 'tools'
    $pythonDir = Join-Path $tools 'python'
    $pythonExe = Join-Path $pythonDir 'python.exe'
    $sconsLauncher = Join-Path $tools 'scons.py'
    $sitePackages = Join-Path $pythonDir 'Lib\site-packages'
    $sconsInit = Join-Path $sitePackages 'SCons\__init__.py'

    if ((Test-Path -LiteralPath $pythonExe -PathType Leaf) -and
        (Test-Path -LiteralPath $sconsLauncher -PathType Leaf) -and
        (Test-Path -LiteralPath $sconsInit -PathType Leaf)) {
        try {
            $previousEap = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                $check = (& $pythonExe -c "import sys, SCons; print(sys.version.split()[0] + '|' + SCons.__version__)" 2>&1)
                $checkCode = $LASTEXITCODE
            }
            finally {
                $ErrorActionPreference = $previousEap
            }
            if ($checkCode -eq 0) {
                Write-WorkerLog "Using existing portable Python/SCons: $check"
                return [pscustomobject]@{
                    PythonExe = $pythonExe
                    SconsLauncher = $sconsLauncher
                    Version = [string]$check
                    PythonVersion = $script:PythonVersion
                    SconsVersion = $script:SconsVersion
                }
            }
        }
        catch { }
        Write-WorkerLog 'Existing portable Python/SCons is incomplete; replacing it.'
    }

    if (Test-Path -LiteralPath $pythonDir) {
        Remove-Item -LiteralPath $pythonDir -Recurse -Force
    }
    if (Test-Path -LiteralPath $sconsLauncher) {
        Remove-Item -LiteralPath $sconsLauncher -Force -ErrorAction SilentlyContinue
    }

    $downloads = Join-Path $tools 'downloads'
    Ensure-Directory $downloads
    Write-WorkerLog "Preparing isolated Python $($script:PythonVersion) and SCons $($script:SconsVersion)."
    $pythonArchive = Join-Path $downloads 'python-embed.zip'
    Invoke-DownloadFile -Url $script:PythonZipUrl -Destination $pythonArchive -Label "Python $($script:PythonVersion) embeddable" -ExpectedSha256 $script:PythonZipSha256
    Expand-ZipTrusted -ArchivePath $pythonArchive -DestinationPath $pythonDir -Label 'Python runtime'

    $pythonExe = Join-Path $pythonDir 'python.exe'
    if (-not (Test-Path -LiteralPath $pythonExe -PathType Leaf)) {
        throw 'The Python embeddable archive did not contain python.exe.'
    }

    $pthFile = @(Get-ChildItem -LiteralPath $pythonDir -Filter 'python*._pth' -File | Select-Object -First 1)
    if ($pthFile.Count -eq 0) {
        $zipFile = Get-ChildItem -LiteralPath $pythonDir -Filter 'python*.zip' -File | Select-Object -First 1
        $zipName = if ($zipFile) { $zipFile.Name } else { 'python314.zip' }
        Write-Utf8NoBom -Path (Join-Path $pythonDir 'python._pth') -Text ($zipName + "`r`n.`r`nLib\site-packages`r`nimport site`r`n")
    }
    else {
        $pthPath = $pthFile[0].FullName
        $lines = @(Get-Content -LiteralPath $pthPath)
        $filtered = @($lines | Where-Object { $_.Trim() -ne 'import site' -and $_.Trim() -ne 'Lib\site-packages' })
        $filtered += 'Lib\site-packages'
        $filtered += 'import site'
        Write-Utf8NoBom -Path $pthPath -Text (($filtered -join "`r`n") + "`r`n")
    }

    Ensure-Directory $sitePackages
    $wheel = Join-Path $downloads 'scons.whl'
    Invoke-DownloadFile -Url $script:SconsWheelUrl -Destination $wheel -Label "SCons $($script:SconsVersion)" -ExpectedSha256 $script:SconsWheelSha256
    Expand-ZipSafe -ArchivePath $wheel -DestinationPath $sitePackages
    if (-not (Test-Path -LiteralPath (Join-Path $sitePackages 'SCons\__init__.py') -PathType Leaf)) {
        throw 'The SCons wheel did not contain the expected SCons package.'
    }

    $launcher = @'
import sys
from SCons.Script import main

if __name__ == "__main__":
    sys.exit(main())
'@
    Write-Utf8NoBom -Path $sconsLauncher -Text ($launcher + "`r`n")

    $previousEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $pyVersionOut = @(& $pythonExe -c "import sys; print(sys.version.split()[0])" 2>&1)
        $pyCode = $LASTEXITCODE
        $sconsOut = @(& $pythonExe $sconsLauncher --version 2>&1)
        $sconsCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousEap
    }
    $pyVersion = if ($pyVersionOut.Count -gt 0) { [string]$pyVersionOut[0] } else { 'unknown' }
    $sconsVersion = (@($sconsOut | Where-Object { $_ -match '\bSCons\b.*\d+\.\d+\.\d+' }) | Select-Object -First 1)
    if (-not $sconsVersion) { $sconsVersion = if ($sconsOut.Count -gt 0) { [string]$sconsOut[0] } else { 'SCons version unknown' } }
    if ($pyCode -ne 0) { throw "The isolated Python runtime failed to start: $pyVersion" }
    if ($sconsCode -ne 0) { throw "The isolated SCons installation failed to start: $sconsVersion" }
    Write-WorkerLog "Isolated Python ready: $pyVersion"
    Write-WorkerLog "Isolated SCons ready: $sconsVersion"

    return [pscustomobject]@{
        PythonExe = $pythonExe
        SconsLauncher = $sconsLauncher
        Version = "$pyVersion | $sconsVersion"
        PythonVersion = [string]$pyVersion
        SconsVersion = [string]$sconsVersion
    }
}

function Get-MinGWCompiler {
    param([string]$Prefix)

    if ([string]::IsNullOrWhiteSpace($Prefix)) { return '' }
    foreach ($name in @('x86_64-w64-mingw32-gcc.exe', 'gcc.exe')) {
        $candidate = Join-Path $Prefix "bin\$name"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    return ''
}

function Ensure-MinGW {
    param([string]$InstallRoot)

    $tools = Join-Path $InstallRoot 'tools'
    $mingwPrefix = Join-Path $tools 'mingw64'
    $existingCompiler = Get-MinGWCompiler $mingwPrefix
    if ($existingCompiler) {
        try {
            $compilerOut = @(& $existingCompiler --version 2>&1)
            $compilerCode = $LASTEXITCODE
            $version = if ($compilerOut.Count -gt 0) { [string]$compilerOut[0] } else { 'gcc version unknown' }
            if ($compilerCode -eq 0) {
                Write-WorkerLog "Using existing portable MinGW: $version"
                return [pscustomobject]@{
                    Prefix = $mingwPrefix
                    Compiler = $existingCompiler
                    Version = [string]$version
                    Asset = 'existing'
                }
            }
        }
        catch { }
        Write-WorkerLog 'Existing portable MinGW is not usable; replacing it.'
        Remove-Item -LiteralPath $mingwPrefix -Recurse -Force -ErrorAction SilentlyContinue
    }

    $downloads = Join-Path $tools 'downloads'
    Ensure-Directory $downloads
    $fallbackUrl = 'https://github.com/brechtsanders/winlibs_mingw/releases/download/16.2.0posix-23.1.3-14.0.0-ucrt-r3/winlibs-x86_64-posix-seh-gcc-16.2.0-llvm-23.1.3-mingw-w64ucrt-14.0.0-r3.zip'
    $fallbackSha = '1f04e482797dc5f71fe2875cf2b743bfb9f5fd1de0955fdd3118438c0432ba5f'
    $url = $fallbackUrl
    $sha = $fallbackSha
    $assetName = 'winlibs fallback asset'

    try {
        $release = Get-GitHubReleaseInfo 'brechtsanders/winlibs_mingw'
        $asset = @($release.assets | Where-Object {
            $_.name -match '^winlibs-x86_64-posix-seh-gcc-.*-mingw-w64.*\.zip$' -and
            $_.name -notmatch 'llvm'
        } | Select-Object -First 1)
        if ($asset.Count -eq 0) {
            $asset = @($release.assets | Where-Object {
                $_.name -match '^winlibs-x86_64-posix-seh-.*\.zip$'
            } | Select-Object -First 1)
        }
        if ($asset.Count -gt 0) {
            $url = [string]$asset[0].browser_download_url
            $digest = Get-ReleaseAssetSha256 $asset[0]
            $sha = if ($digest) { $digest } else { '' }
            $assetName = [string]$asset[0].name
            Write-WorkerLog "Selected MinGW toolchain: $assetName"
        }
    }
    catch {
        Write-WorkerLog ("Could not query the latest winlibs release; using the pinned fallback. " + $_.Exception.Message) 'WARN'
    }

    $archive = Join-Path $downloads 'mingw.zip'
    Invoke-DownloadFile -Url $url -Destination $archive -Label 'portable MinGW-w64 toolchain' -ExpectedSha256 $sha
    $extractDir = Join-Path $tools '_mingw_extract'
    if (Test-Path -LiteralPath $extractDir) { Remove-Item -LiteralPath $extractDir -Recurse -Force }
    Expand-ZipTrusted -ArchivePath $archive -DestinationPath $extractDir -Label 'MinGW-w64'

    $compiler = Get-ChildItem -LiteralPath $extractDir -Filter 'x86_64-w64-mingw32-gcc.exe' -Recurse -File | Select-Object -First 1
    if ($null -eq $compiler) {
        $compiler = Get-ChildItem -LiteralPath $extractDir -Filter 'gcc.exe' -Recurse -File | Select-Object -First 1
    }
    if ($null -eq $compiler) { throw 'MinGW-w64 was extracted, but no x86_64 gcc compiler was found.' }
    $prefix = Split-Path -Parent (Split-Path -Parent $compiler.FullName)
    if (Test-Path -LiteralPath $mingwPrefix) { Remove-Item -LiteralPath $mingwPrefix -Recurse -Force }
    Move-Item -LiteralPath $prefix -Destination $mingwPrefix
    if (Test-Path -LiteralPath $extractDir) { Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue }

    $compiler = Get-MinGWCompiler $mingwPrefix
    if (-not $compiler) { throw 'The MinGW toolchain was installed, but gcc could not be located.' }
    $compilerOut = @(& $compiler --version 2>&1)
    $compilerCode = $LASTEXITCODE
    $version = if ($compilerOut.Count -gt 0) { [string]$compilerOut[0] } else { 'gcc version unknown' }
    if ($compilerCode -ne 0) { throw 'The portable MinGW compiler failed to run.' }
    Write-WorkerLog "MinGW installed: $version"
    return [pscustomobject]@{
        Prefix = $mingwPrefix
        Compiler = $compiler
        Version = [string]$version
        Asset = $assetName
    }
}

function Set-ToolchainEnvironment {
    param(
        [string]$InstallRoot,
        [object]$Git,
        [object]$Python,
        [object]$MinGW
    )

    $tools = Join-Path $InstallRoot 'tools'
    $temp = Join-Path $tools 'temp'
    $homeDir = Join-Path $tools 'home'
    Ensure-Directory $temp
    Ensure-Directory $homeDir

    foreach ($name in @(
        'PYTHONPATH', 'PYTHONHOME', 'PYTHONSTARTUP', 'SCONSFLAGS',
        'CC', 'CXX', 'AR', 'RANLIB', 'AS', 'CFLAGS', 'CXXFLAGS', 'CPPFLAGS',
        'LDFLAGS', 'CPATH', 'LIBRARY_PATH', 'MSYSTEM', 'VCINSTALLDIR',
        'VCTOOLSINSTALLDIR', 'VSINSTALLDIR', 'Platform',
        'INCLUDE', 'LIB', 'LIBPATH', 'WindowsSdkDir', 'WindowsSDKVersion',
        'UCRTVersion', 'VCToolsVersion', 'GCC_EXEC_PREFIX',
        'GIT_DIR', 'GIT_WORK_TREE'
    )) {
        Remove-Item -Path ("Env:" + $name) -ErrorAction SilentlyContinue
    }

    $env:TEMP = $temp
    $env:TMP = $temp
    $env:HOME = $homeDir
    $env:APPDATA = Join-Path $homeDir 'AppData\Roaming'
    Ensure-Directory $env:APPDATA
    $env:GIT_CONFIG_GLOBAL = Join-Path $tools 'gitconfig'
    $env:GIT_CONFIG_NOSYSTEM = '1'
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GCM_INTERACTIVE = 'never'
    $env:PYTHONNOUSERSITE = '1'
    $env:PYTHONUTF8 = '1'
    $env:PYTHONIOENCODING = 'utf-8'
    $env:MINGW_PREFIX = $MinGW.Prefix
    $env:SCONSFLAGS = ''

    $pathParts = New-Object 'System.Collections.Generic.List[string]'
    if ($Python) {
        [void]$pathParts.Add((Split-Path -Parent $Python.PythonExe))
        [void]$pathParts.Add((Split-Path -Parent $Python.SconsLauncher))
    }
    if ($MinGW) { [void]$pathParts.Add((Join-Path $MinGW.Prefix 'bin')) }
    if ($Git -and $Git.Portable) { [void]$pathParts.Add($Git.Directory) }

    foreach ($base in @(
        $env:SystemRoot,
        (Join-Path $env:SystemRoot 'System32'),
        (Join-Path $env:SystemRoot 'System32\Wbem'),
        (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0')
    )) {
        if ($base) { [void]$pathParts.Add($base) }
    }
    foreach ($part in @($env:Path -split ';')) {
        if (-not [string]::IsNullOrWhiteSpace($part)) { [void]$pathParts.Add($part) }
    }

    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $unique = New-Object 'System.Collections.Generic.List[string]'
    foreach ($part in $pathParts) {
        if ($seen.Add($part)) { [void]$unique.Add($part) }
    }
    $env:Path = ($unique -join ';')
}

function Test-GitRepository {
    param(
        [object]$Git,
        [string]$Path
    )

    if ($null -eq $Git -or [string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath (Join-Path $Path '.git'))) { return $false }
    return $true
}

function Initialize-ImportedRepository {
    param(
        [object]$Git,
        [string]$RepositoryPath,
        [string]$UpstreamUrl
    )

    if (-not (Test-GitRepository -Git $Git -Path $RepositoryPath)) {
        & $Git.Exe -C $RepositoryPath init -q 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
        if ($LASTEXITCODE -ne 0) { throw 'Failed to initialize Git metadata for the imported repository.' }
    }
    & $Git.Exe -C $RepositoryPath config core.longpaths true 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
    if ($UpstreamUrl) {
        $remotes = @(& $Git.Exe -C $RepositoryPath remote 2>&1)
        if ($remotes -contains 'upstream') {
            & $Git.Exe -C $RepositoryPath remote set-url upstream $UpstreamUrl 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
        }
        else {
            & $Git.Exe -C $RepositoryPath remote add upstream $UpstreamUrl 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
        }
        if ($LASTEXITCODE -ne 0) { Write-WorkerLog 'Could not configure the upstream remote.' 'WARN' }
    }
}

function Install-RepositoryFromGit {
    param(
        [object]$Git,
        [string]$Source,
        [string]$Destination,
        [string]$Branch
    )

    $gitArgs = @('-c', 'core.longpaths=true', 'clone', '--depth', '1', '--single-branch', '--no-tags')
    if (-not [string]::IsNullOrWhiteSpace($Branch)) {
        $gitArgs += @('--branch', $Branch.Trim())
    }
    $gitArgs += @('--', $Source, $Destination)
    Write-WorkerLog "Cloning $(Get-RedactedReference $Source) into $Destination"
    $code = Invoke-LoggedNative -FilePath $Git.Exe -Arguments $gitArgs -Label 'Cloning repository' -AllowFailure
    if ($code -ne 0) {
        throw 'Git clone failed. Check the repository URL, branch, credentials, and network connection in the log.'
    }
}

function Install-RepositoryFromFolder {
    param(
        [object]$Git,
        [string]$Source,
        [string]$Destination
    )

    Write-WorkerLog "Importing local repository folder: $Source"
    Ensure-Directory $Destination
    Get-ChildItem -LiteralPath $Source -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $Destination -Recurse -Force
    }
    Initialize-ImportedRepository -Git $Git -RepositoryPath $Destination -UpstreamUrl ''
}

function Find-SourceRootInArchive {
    param([string]$ExtractDir)

    $rootConstruct = Join-Path $ExtractDir 'SConstruct'
    if (Test-Path -LiteralPath $rootConstruct -PathType Leaf) { return $ExtractDir }
    $constructs = @(Get-ChildItem -LiteralPath $ExtractDir -Filter 'SConstruct' -Recurse -File -ErrorAction SilentlyContinue)
    if ($constructs.Count -eq 1) { return $constructs[0].DirectoryName }
    if ($constructs.Count -eq 0) { throw 'The imported archive does not contain a Godot SConstruct file.' }
    throw 'The imported archive contains multiple Godot source trees. Import a repository folder or a single-source archive instead.'
}

function Install-RepositoryFromArchive {
    param(
        [object]$Git,
        [string]$ArchivePath,
        [string]$Destination,
        [string]$StagingRoot
    )

    if (Test-Path -LiteralPath $StagingRoot) { Remove-Item -LiteralPath $StagingRoot -Recurse -Force }
    Expand-ZipSafe -ArchivePath $ArchivePath -DestinationPath $StagingRoot
    $sourceRoot = Find-SourceRootInArchive $StagingRoot
    Write-WorkerLog "Importing Godot source archive: $ArchivePath"
    Ensure-Directory $Destination
    Get-ChildItem -LiteralPath $sourceRoot -Force | ForEach-Object {
        Move-Item -LiteralPath $_.FullName -Destination $Destination -Force
    }
    if (Test-Path -LiteralPath $StagingRoot) { Remove-Item -LiteralPath $StagingRoot -Recurse -Force -ErrorAction SilentlyContinue }
    Initialize-ImportedRepository -Git $Git -RepositoryPath $Destination -UpstreamUrl ''
}

function Install-GodotRepository {
    param(
        [object]$Config,
        [object]$Git,
        [string]$InstallRoot
    )

    $repo = Join-Path $InstallRoot 'repo'
    $staging = Join-Path $InstallRoot '.import-staging'
    $downloads = Join-Path $InstallRoot 'tools\downloads'
    $imported = [string](Get-Prop $Config 'importedSource' '')
    $source = [string](Get-Prop $Config 'sourceUrl' '')
    $upstream = [string](Get-Prop $Config 'upstreamUrl' '')
    $branch = [string](Get-Prop $Config 'branch' '')

    if (Test-Path -LiteralPath $repo) { Remove-Item -LiteralPath $repo -Recurse -Force }

    if (-not [string]::IsNullOrWhiteSpace($imported)) {
        $importValue = $imported.Trim()
        $localPath = Get-CanonicalPath $importValue
        if (-not [string]::IsNullOrEmpty($localPath) -and (Test-Path -LiteralPath $localPath -PathType Container)) {
            if (Test-Path -LiteralPath (Join-Path $localPath '.git')) {
                Write-WorkerLog 'Imported path is a Git checkout; cloning it locally.'
                Install-RepositoryFromGit -Git $Git -Source $localPath -Destination $repo -Branch ''
            }
            else {
                Install-RepositoryFromFolder -Git $Git -Source $localPath -Destination $repo
            }
        }
        elseif ((-not [string]::IsNullOrEmpty($localPath)) -or ($importValue -match '(?i)\.zip($|[?#])')) {
            $archive = $localPath
            if ([string]::IsNullOrEmpty($archive) -or -not (Test-Path -LiteralPath $archive -PathType Leaf)) {
                Ensure-Directory $downloads
                $archive = Join-Path $downloads 'imported-source.zip'
                Invoke-DownloadFile -Url $importValue -Destination $archive -Label 'imported source archive'
            }
            Install-RepositoryFromArchive -Git $Git -ArchivePath $archive -Destination $repo -StagingRoot $staging
        }
        else {
            Write-WorkerLog "Imported source is a Git repository: $(Get-RedactedReference $importValue)"
            Install-RepositoryFromGit -Git $Git -Source $importValue -Destination $repo -Branch $branch
        }
    }
    else {
        Install-RepositoryFromGit -Git $Git -Source $source -Destination $repo -Branch $branch
    }

    if (-not (Test-Path -LiteralPath (Join-Path $repo 'SConstruct') -PathType Leaf)) {
        throw 'The selected source does not look like a Godot source tree: SConstruct is missing.'
    }

    if (Test-GitRepository -Git $Git -Path $repo) {
        & $Git.Exe -C $repo config core.longpaths true 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
        if ($upstream) {
            $remotes = @(& $Git.Exe -C $repo remote 2>&1)
            if ($remotes -contains 'upstream') {
                & $Git.Exe -C $repo remote set-url upstream $upstream 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
            }
            else {
                & $Git.Exe -C $repo remote add upstream $upstream 2>&1 | ForEach-Object { Write-WorkerLog ([string]$_) }
            }
            if ($LASTEXITCODE -eq 0) {
                Write-WorkerLog "Upstream remote configured: $(Get-RedactedReference $upstream)"
            }
            else {
                Write-WorkerLog 'Could not configure the upstream remote.' 'WARN'
            }
        }

        $gitmodules = Join-Path $repo '.gitmodules'
        if (Test-Path -LiteralPath $gitmodules -PathType Leaf) {
            $submoduleCode = Invoke-LoggedNative -FilePath $Git.Exe `
                -Arguments @('-C', $repo, 'submodule', 'update', '--init', '--recursive', '--depth', '1') `
                -Label 'Updating Git submodules' -AllowFailure
            if ($submoduleCode -ne 0) { throw 'Git submodule initialization failed.' }
        }
    }

    $revision = 'imported'
    if (Test-GitRepository -Git $Git -Path $repo) {
        try {
            $rev = @(& $Git.Exe -C $repo rev-parse --short --verify --quiet HEAD 2>$null)
            if ($LASTEXITCODE -eq 0 -and $rev.Count -gt 0) { $revision = [string]$rev[0] }
        }
        catch { }
    }
    Write-WorkerLog "Source ready at $repo (revision: $revision)"
    return [pscustomobject]@{
        RepoPath = $repo
        Revision = $revision
    }
}

function Get-RecommendedBuildJobs {
    $cores = [Environment]::ProcessorCount
    if ($cores -lt 1) { $cores = 1 }
    $freeMb = 0
    try {
        $sample = Get-Counter '\Memory\Available MBytes' -ErrorAction Stop
        if ($sample -and $sample.CounterSamples.Count -gt 0) {
            $freeMb = [double]$sample.CounterSamples[0].CookedValue
        }
    }
    catch { }
    if ($freeMb -gt 0) {
        $jobs = [Math]::Floor(($freeMb - 1536) / 1200)
        if ($jobs -lt 1) { $jobs = 1 }
        if ($jobs -gt $cores) { $jobs = $cores }
        if ($jobs -gt 8) { $jobs = 8 }
        return [pscustomobject]@{ Jobs = [int]$jobs; Reason = ("{0:N0} MB available memory, {1} logical CPUs" -f $freeMb, $cores) }
    }
    $fallback = [Math]::Max(1, [Math]::Min(2, $cores - 1))
    return [pscustomobject]@{ Jobs = [int]$fallback; Reason = ("{0} logical CPUs (memory counter unavailable)" -f $cores) }
}

function Invoke-GodotBuild {
    param(
        [string]$InstallRoot,
        [object]$Python,
        [object]$MinGW,
        [string]$RepoPath
    )

    $expected = Join-Path $RepoPath 'bin\godot.windows.editor.x86_64.exe'
    if (Test-Path -LiteralPath $expected -PathType Leaf) {
        Write-WorkerLog "Existing build output found: $expected"
        return [pscustomobject]@{
            ExePath = $expected
            RelativePath = 'repo\bin\godot.windows.editor.x86_64.exe'
            BuildCommand = @()
        }
    }

    $jobInfo = Get-RecommendedBuildJobs
    Write-WorkerStatus -State 'running' -Percent 55 -Stage 'Compiling Godot' -Message ("Building the editor with {0} parallel job(s). This can take 30-90 minutes on a typical PC." -f $jobInfo.Jobs)
    $buildArgs = @(
        ("--jobs=" + $jobInfo.Jobs),
        'platform=windows',
        'target=editor',
        'arch=x86_64',
        'use_mingw=yes',
        "mingw_prefix=$($MinGW.Prefix)",
        'd3d12=no',
        'accesskit=no',
        'angle=no'
    )
    $command = @($Python.PythonExe, $Python.SconsLauncher) + $buildArgs
    Write-WorkerLog ("Build parallelism: {0} job(s) based on {1}." -f $jobInfo.Jobs, $jobInfo.Reason)
    Write-WorkerLog ('Build command: "' + $Python.PythonExe + '" "' + $Python.SconsLauncher + '" ' + ($buildArgs -join ' '))
    Write-WorkerLog 'Compiling with the isolated MinGW toolchain. Log output is streamed live.'

    $exitCode = Invoke-LoggedNative -FilePath $Python.PythonExe -Arguments (@($Python.SconsLauncher) + $buildArgs) -WorkingDirectory $RepoPath -Label 'Godot SCons build' -AllowFailure
    if ($exitCode -ne 0) {
        throw "Godot compilation failed with exit code $exitCode. Review the compiler output in the log."
    }

    $outputs = @(Get-ChildItem -LiteralPath (Join-Path $RepoPath 'bin') -Filter 'godot.windows.editor.*.exe' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch '\.console\.exe$' } |
        Sort-Object LastWriteTime -Descending)
    if ($outputs.Count -eq 0) {
        throw 'The build finished, but no godot.windows.editor.*.exe was produced in repo\bin.'
    }
    $exe = $outputs[0].FullName
    $relative = Get-RelativePathForDisplay -BasePath $InstallRoot -FullPath $exe
    Write-WorkerLog "Build output: $exe ($(Format-ByteSize $outputs[0].Length))"
    return [pscustomobject]@{
        ExePath = $exe
        RelativePath = $relative
        BuildCommand = $command
    }
}

function New-InstanceSnapshot {
    param(
        [object]$Config,
        [string]$Status = 'Installed',
        [object]$BuildInfo = $null
    )

    $install = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $snapshot = [ordered]@{
        managedBy = $script:AppName
        schema = $script:SchemaVersion
        instanceName = [string](Get-Prop $Config 'instanceName' (Get-InstanceNameFromPath $install))
        installDir = $install
        appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
        appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
        port = [int](Get-Prop $Config 'port' 7007)
        sourceUrl = [string](Get-Prop $Config 'sourceUrl' '')
        upstreamUrl = [string](Get-Prop $Config 'upstreamUrl' '')
        importedSource = [string](Get-Prop $Config 'importedSource' '')
        branch = [string](Get-Prop $Config 'branch' '')
        spriteSkills = [bool](Get-Prop $Config 'spriteSkills' $false)
        spriteProject = Get-CanonicalPath ([string](Get-Prop $Config 'spriteProject' ''))
        spriteRevision = [string](Get-Prop $Config 'spriteRevision' '')
        spriteSkillsCount = [int](Get-Prop $Config 'spriteSkillsCount' 0)
        installerVersion = $script:InstallerVersion
        status = $Status
        lastAction = [string](Get-Prop $Config 'action' '')
        updatedAt = Get-IsoNow
    }
    if ($BuildInfo) {
        $snapshot.buildOutput = [string](Get-Prop $BuildInfo 'RelativePath' '')
        $snapshot.buildCommand = @(Get-Prop $BuildInfo 'BuildCommand' @())
        $snapshot.repoRevision = [string](Get-Prop $BuildInfo 'Revision' '')
    }
    return [pscustomobject]$snapshot
}

function Write-InstanceMetadata {
    param(
        [object]$Config,
        [string]$Status = 'Installing',
        [object]$BuildInfo = $null
    )

    $install = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
    $appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
    $snapshot = New-InstanceSnapshot -Config $Config -Status $Status -BuildInfo $BuildInfo

    Ensure-Directory $install
    Write-JsonFile -Path (Join-Path $install $script:InstanceMarker) -Object $snapshot

    if ($appHome) {
        Ensure-Directory $appHome
        Ensure-Directory (Join-Path $appHome '.godot-forge')
        Write-JsonFile -Path (Join-Path $appHome '.godot-forge\instance.json') -Object $snapshot
    }
    if ($appData) {
        Ensure-Directory $appData
        Write-JsonFile -Path (Join-Path $appData '.godot-forge-instance.json') -Object $snapshot
    }
    return $snapshot
}

function Write-LaunchPowerShellScript {
    param([string]$EngineDir)

    $launchScript = @'
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms | Out-Null

function Show-LaunchError {
    param([string]$Message)
    [void][System.Windows.Forms.MessageBox]::Show(
        $Message,
        'Godot Forge - Launch',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    )
}

function Test-TcpPortFree {
    param([int]$Port)
    $listener = $null
    try {
        $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
        $listener.Server.ExclusiveAddressUse = $true
        $listener.Start()
        return $true
    }
    catch {
        return $false
    }
    finally {
        if ($null -ne $listener) { try { $listener.Stop() } catch { } }
    }
}

function Find-TcpPort {
    param([int]$Start, [int]$Skip)
    for ($port = $Start; $port -lt [Math]::Min(65535, $Start + 300); $port++) {
        if ($port -eq $Skip) { continue }
        if (Test-TcpPortFree $port) { return $port }
    }
    return 0
}

function Quote-ProcessArgument {
    param([string]$Value)
    if ($Value -notmatch '[\s"]' -and $Value.Length -gt 0) { return $Value }
    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append('"')
    $slashes = 0
    foreach ($ch in $Value.ToCharArray()) {
        if ($ch -eq '\') {
            $slashes++
            continue
        }
        if ($ch -eq '"') {
            [void]$builder.Append('\' * (($slashes * 2) + 1))
            [void]$builder.Append('"')
            $slashes = 0
        }
        else {
            if ($slashes -gt 0) { [void]$builder.Append('\' * $slashes) }
            [void]$builder.Append($ch)
            $slashes = 0
        }
    }
    if ($slashes -gt 0) { [void]$builder.Append('\' * ($slashes * 2)) }
    [void]$builder.Append('"')
    return $builder.ToString()
}

function Save-LaunchConfig {
    param([object]$Config, [string]$Path)
    $json = ConvertTo-Json -InputObject $Config -Depth 10
    $tmp = "$Path.tmp.$PID"
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($tmp, $json + [Environment]::NewLine, $encoding)
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

try {
    $root = Split-Path -Parent $PSScriptRoot
    $configPath = Join-Path $root 'instance.json'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        throw "The instance configuration is missing:`r`n$configPath`r`n`r`nRun Repair.bat or install again."
    }
    $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json

    $appHome = [string]$config.appHome
    $appData = [string]$config.appData
    if ([string]::IsNullOrWhiteSpace($appHome) -or [string]::IsNullOrWhiteSpace($appData)) {
        throw 'The instance configuration does not contain the App Home and AppData paths.'
    }
    if ($appHome -match '(?i)\\OneDrive(?: - [^\\]+)?(?:\\|$)' -or $appData -match '(?i)\\OneDrive(?: - [^\\]+)?(?:\\|$)') {
        throw 'A configured path is inside OneDrive. Repair the instance with local paths.'
    }

    [void][IO.Directory]::CreateDirectory($appHome)
    [void][IO.Directory]::CreateDirectory($appData)
    [void][IO.Directory]::CreateDirectory((Join-Path $appData 'logs'))
    [void][IO.Directory]::CreateDirectory((Join-Path $appData 'temp'))
    [void][IO.Directory]::CreateDirectory((Join-Path $appData 'roaming'))
    [void][IO.Directory]::CreateDirectory((Join-Path $appData 'local'))

    $exe = ''
    if ($config.buildOutput) {
        $candidate = Join-Path $root ([string]$config.buildOutput)
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $exe = $candidate }
    }
    if ([string]::IsNullOrWhiteSpace($exe)) {
        $candidate = Join-Path $root 'repo\bin\godot.windows.editor.x86_64.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $exe = $candidate }
    }
    if ([string]::IsNullOrWhiteSpace($exe)) {
        $found = @(Get-ChildItem -LiteralPath (Join-Path $root 'repo\bin') -Filter 'godot.windows.editor.*.exe' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '\.console\.exe$' } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1)
        if ($found.Count -gt 0) { $exe = $found[0].FullName }
    }
    if ([string]::IsNullOrWhiteSpace($exe) -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            "The Godot editor build was not found.`r`n`r`nRun Repair now?",
            'Godot Forge - Build missing',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        if ($answer -eq [System.Windows.Forms.DialogResult]::Yes) {
            $repair = Join-Path $root 'Repair.bat'
            if (Test-Path -LiteralPath $repair -PathType Leaf) {
                Start-Process -FilePath $repair -WorkingDirectory $root | Out-Null
            }
            else {
                Show-LaunchError 'Repair.bat is missing. Reinstall the instance from installer.bat.'
            }
        }
        exit
    }

    $port = 0
    if (-not [int]::TryParse([string]$config.port, [ref]$port)) { $port = 7007 }
    if (-not (Test-TcpPortFree $port)) {
        $newPort = Find-TcpPort -Start 7007 -Skip $port
        if ($newPort -eq 0) {
            throw "The configured debug port $port is busy and no alternate free port was found."
        }
        $oldPort = $port
        $port = $newPort
        $config.port = $port
        Save-LaunchConfig -Config $config -Path $configPath
        [void][System.Windows.Forms.MessageBox]::Show(
            "Debug port $oldPort was busy. This instance will use port $port instead.",
            'Godot Forge - Port changed',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
    }

    $env:APPDATA = Join-Path $appData 'roaming'
    $env:LOCALAPPDATA = Join-Path $appData 'local'
    $env:TEMP = Join-Path $appData 'temp'
    $env:TMP = $env:TEMP
    $env:GODOT_FORGE_PORT = [string]$port
    $pathParts = @(
        (Join-Path $root 'tools\python'),
        (Join-Path $root 'tools\mingw64\bin'),
        (Join-Path $root 'tools\git\cmd')
    ) + @($env:Path -split ';' | Where-Object { $_ })
    $env:Path = (($pathParts | Select-Object -Unique) -join ';')

    $arguments = New-Object 'System.Collections.Generic.List[string]'
    if (Test-Path -LiteralPath (Join-Path $appHome 'project.godot') -PathType Leaf) {
        [void]$arguments.Add('--editor')
        [void]$arguments.Add('--path')
        [void]$arguments.Add($appHome)
    }
    else {
        [void]$arguments.Add('--project-manager')
    }
    [void]$arguments.Add('--debug-server')
    [void]$arguments.Add("tcp://127.0.0.1:$port")
    [void]$arguments.Add('--log-file')
    [void]$arguments.Add((Join-Path $appData 'logs\editor.log'))

    $argumentString = (($arguments | ForEach-Object { Quote-ProcessArgument $_ }) -join ' ')
    Start-Process -FilePath $exe -WorkingDirectory $appHome -ArgumentList $argumentString | Out-Null
}
catch {
    Show-LaunchError $_.Exception.Message
}
'@
    Write-Utf8NoBom -Path (Join-Path $EngineDir 'launch.ps1') -Text $launchScript
}

function Write-BatchFile {
    param(
        [string]$Path,
        [string]$Content
    )

    $normalized = ($Content -replace "`r`n", "`n") -replace "`n", "`r`n"
    [IO.File]::WriteAllText($Path, $normalized, [Text.Encoding]::ASCII)
}

function Write-LaunchersAndDocs {
    param(
        [object]$Config,
        [object]$BuildInfo,
        [object]$ToolInfo = $null
    )

    $root = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $engineDir = Join-Path $root 'engine'
    Ensure-Directory $engineDir

    $self = [string](Get-Prop $Config 'installerSelf' '')
    if ([string]::IsNullOrWhiteSpace($self) -or -not (Test-Path -LiteralPath $self -PathType Leaf)) {
        $envSelf = [string]$env:GODOT_FORGE_SELF
        if (-not [string]::IsNullOrWhiteSpace($envSelf) -and (Test-Path -LiteralPath $envSelf -PathType Leaf)) {
            $self = $envSelf
        }
    }
    if ([string]::IsNullOrWhiteSpace($self) -or -not (Test-Path -LiteralPath $self -PathType Leaf)) {
        throw 'The installer could not copy itself into the instance. Run installer.bat again from its original file.'
    }
    if (-not $self.EndsWith('.bat', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Repair.bat and Uninstall.bat can only be generated when the wizard is launched from installer.bat.'
    }
    $selfDest = Join-Path $engineDir 'installer.bat'
    if (-not (Test-SamePath $self $selfDest)) {
        Copy-Item -LiteralPath $self -Destination $selfDest -Force
    }
    if (-not (Test-Path -LiteralPath $selfDest -PathType Leaf)) {
        throw 'The installer engine could not be copied into the instance.'
    }

    Write-LaunchPowerShellScript -EngineDir $engineDir

    $launchBat = @'
@echo off
setlocal
title Godot - Launch
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0engine\launch.ps1"
exit /b
'@
    Write-BatchFile -Path (Join-Path $root 'Launch.bat') -Content $launchBat

    $repairBat = @'
@echo off
setlocal
title Godot Forge - Repair
if not exist "%~dp0engine\installer.bat" (
    echo The installer engine is missing. Run installer.bat again.
    pause
    exit /b 1
)
set "GODOT_FORGE_ACTION=Repair"
set "GODOT_FORGE_CONFIG=%~dp0instance.json"
set "GODOT_FORGE_FROM_WRAPPER=1"
call "%~dp0engine\installer.bat"
exit /b %ERRORLEVEL%
'@
    Write-BatchFile -Path (Join-Path $root 'Repair.bat') -Content $repairBat

    $uninstallBat = @'
@echo off
setlocal
title Godot Forge - Uninstall
if not exist "%~dp0engine\installer.bat" (
    echo The installer engine is missing. Run installer.bat again.
    pause
    exit /b 1
)
set "GODOT_FORGE_ACTION=Uninstall"
set "GODOT_FORGE_CONFIG=%~dp0instance.json"
set "GODOT_FORGE_FROM_WRAPPER=1"
call "%~dp0engine\installer.bat"
exit /b %ERRORLEVEL%
'@
    Write-BatchFile -Path (Join-Path $root 'Uninstall.bat') -Content $uninstallBat

    $appHome = [string](Get-Prop $Config 'appHome' '')
    $appData = [string](Get-Prop $Config 'appData' '')
    $port = [string](Get-Prop $Config 'port' '')
    $source = Get-RedactedReference ([string](Get-Prop $Config 'sourceUrl' ''))
    $upstream = Get-RedactedReference ([string](Get-Prop $Config 'upstreamUrl' ''))
    $readme = @"
Godot Forge instance
====================

Managed by:      $($script:AppName) $($script:InstallerVersion)
Instance:        $([string](Get-Prop $Config 'instanceName' ''))
Setup timestamp: $(Get-IsoNow)

Paths
-----
Install directory: $root
App Home:          $appHome
AppData:           $appData
Debug TCP port:    $port

Repository
----------
Source:   $source
Upstream: $upstream

Buttons
-------
Launch.bat     Start the built Godot editor. The App Home is the working folder.
Repair.bat     Remove and re-download the checkout/toolchain, then rebuild.
               Projects and files in the App Home are preserved.
Uninstall.bat  Remove the checkout, toolchain, generated launchers, and instance
               metadata. The App Home is always kept. Removing the per-instance
               AppData folder is an opt-in choice in the wizard.

How it works
------------
* The source is built locally with a portable Python/SCons and MinGW toolchain.
* Dependencies live under this install directory. Nothing is installed globally
  and the system PATH is not modified.
* Launch.bat passes Godot's debug server a per-instance TCP port, so isolated
  builds can run side by side.
* Editor settings, caches, and user:// data are redirected to the instance
  AppData folder so separate forks do not share editor state.
* All installer-managed files stay outside OneDrive. OneDrive destinations are
  rejected by the wizard. App Home projects remain outside this install folder.
* Keep project assets and local changes in the App Home, not inside the managed
  repo checkout. Repair reinstalls the repo and does not preserve repo edits.

Logs
----
Installation/repair logs: $root\logs
Uninstall logs:           $appHome\.godot-forge\logs

Notes
-----
* Build output lives in repo\bin. Creating export templates is not part of this
  installer; Godot can manage export templates from the editor.
* If the install folder is moved, Repair.bat and Uninstall.bat cannot locate it.
  Run installer.bat from a new location and repair the existing instance.
* To move or remove an instance, use Uninstall.bat first.
"@
    Write-Utf8NoBom -Path (Join-Path $root 'README.txt') -Text (($readme -replace "`r`n", "`n") -replace "`n", "`r`n")

    return [pscustomobject]@{
        LaunchBat = Join-Path $root 'Launch.bat'
        RepairBat = Join-Path $root 'Repair.bat'
        UninstallBat = Join-Path $root 'Uninstall.bat'
        EngineDir = $engineDir
    }
}

function Write-InstallManifest {
    param(
        [object]$Config,
        [object]$SourceInfo,
        [object]$BuildInfo,
        [object]$ToolInfo,
        [object]$LauncherInfo,
        [object]$ComponentInfo = $null
    )

    $root = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $manifest = [ordered]@{
        managedBy = $script:AppName
        installerVersion = $script:InstallerVersion
        schema = $script:SchemaVersion
        installedAt = Get-IsoNow
        instanceName = [string](Get-Prop $Config 'instanceName' '')
        installDir = $root
        appHome = [string](Get-Prop $Config 'appHome' '')
        appData = [string](Get-Prop $Config 'appData' '')
        port = [int](Get-Prop $Config 'port' 0)
        source = [pscustomobject]@{
            sourceUrl = Get-RedactedReference ([string](Get-Prop $Config 'sourceUrl' ''))
            upstreamUrl = Get-RedactedReference ([string](Get-Prop $Config 'upstreamUrl' ''))
            importedSource = Get-RedactedReference ([string](Get-Prop $Config 'importedSource' ''))
            branch = [string](Get-Prop $Config 'branch' '')
            revision = [string](Get-Prop $SourceInfo 'Revision' '')
        }
        toolchain = $ToolInfo
        build = [pscustomobject]@{
            command = @(Get-Prop $BuildInfo 'BuildCommand' @())
            output = [string](Get-Prop $BuildInfo 'RelativePath' '')
        }
        launchers = $LauncherInfo
        logDirectory = Join-Path $root 'logs'
    }
    if ($null -ne $ComponentInfo) {
        $manifest.components = [pscustomobject]@{ spriteSkills = $ComponentInfo }
    }
    Write-JsonFile -Path (Join-Path $root 'manifest.json') -Object $manifest
}

function Copy-WorkerLogArchive {
    param(
        [object]$Config,
        [string]$Action,
        [switch]$Uninstall
    )

    if (-not (Test-Path -LiteralPath $script:WorkerContext.LogPath -PathType Leaf)) { return '' }
    $targetDir = ''
    if ($Uninstall) {
        $homePath = [string](Get-Prop $Config 'appHome' '')
        if ($homePath) {
            $targetDir = Join-Path $homePath '.godot-forge\logs'
        }
    }
    else {
        $root = [string](Get-Prop $Config 'installDir' '')
        if ($root) {
            $targetDir = Join-Path $root 'logs'
        }
    }
    if ([string]::IsNullOrWhiteSpace($targetDir)) { return '' }
    try {
        Ensure-Directory $targetDir
        $target = Join-Path $targetDir ("{0}-{1}.log" -f $Action.ToLowerInvariant(), (Get-FileTimestamp))
        [IO.File]::Copy($script:WorkerContext.LogPath, $target, $true)
        return $target
    }
    catch {
        Write-WorkerLog ("Could not archive the setup log: " + $_.Exception.Message) 'WARN'
        return ''
    }
}

function Get-ManagedTopLevelNames {
    return @(
        'repo',
        'tools',
        'components',
        'logs',
        'engine',
        'bin',
        'Launch.bat',
        'Repair.bat',
        'Uninstall.bat',
        'README.txt',
        'instance.json',
        'manifest.json',
        '.import-staging',
        '.godot-forge-cleanup'
    )
}

function Remove-ManagedInstallContent {
    param(
        [string]$InstallRoot,
        [switch]$KeepInstanceMetadata
    )

    $root = Get-CanonicalPath $InstallRoot
    $names = @(Get-ManagedTopLevelNames)
    if ($KeepInstanceMetadata) {
        $names = @($names | Where-Object { $_ -ne 'instance.json' })
    }
    foreach ($name in $names) {
        $target = Join-Path $root $name
        if (Test-Path -LiteralPath $target) {
            try {
                Remove-Item -LiteralPath $target -Recurse -Force
                Write-WorkerLog "Removed $name"
            }
            catch {
                throw ("Could not remove '$target'. Close any running Godot editor or tool and retry. " + $_.Exception.Message)
            }
        }
    }
}

function Get-UnknownTopLevelNames {
    param([string]$InstallRoot)

    $managed = @(Get-ManagedTopLevelNames)
    $unknown = New-Object 'System.Collections.Generic.List[string]'
    if (-not (Test-Path -LiteralPath $InstallRoot -PathType Container)) { return @() }
    foreach ($item in @(Get-ChildItem -LiteralPath $InstallRoot -Force -ErrorAction SilentlyContinue)) {
        if ($managed -contains $item.Name) { continue }
        [void]$unknown.Add($item.Name)
    }
    return @($unknown)
}

function Assert-NoProcessesRunningFrom {
    param([string]$InstallRoot)

    $root = Get-CanonicalPath $InstallRoot
    $found = New-Object 'System.Collections.Generic.List[string]'
    foreach ($process in @(Get-Process -ErrorAction SilentlyContinue)) {
        try {
            $path = $process.Path
            if ($path -and (Test-PathInsideOrEqual $path $root)) {
                [void]$found.Add("$($process.ProcessName) (PID $($process.Id))")
            }
        }
        catch { }
    }
    if ($found.Count -gt 0) {
        throw ("Close these processes before continuing: " + ($found -join ', ') + '.')
    }
}

function Invoke-RepairPreparation {
    param(
        [object]$Config,
        [string]$InstallRoot
    )

    Assert-NoProcessesRunningFrom $InstallRoot
    $homePath = [string](Get-Prop $Config 'appHome' '')
    if ($homePath) {
        Ensure-Directory $homePath
        Write-WorkerLog "App Home preservation enabled: $homePath will not be removed."
    }
    Write-WorkerLog 'Removing the previous checkout, portable toolchain, and instance logs.'
    Write-WorkerLog 'Keeping Repair.bat, Uninstall.bat, and the installer copy available for recovery until the new build is ready.'
    foreach ($name in @('repo', 'tools', 'components', 'bin', '.import-staging', 'logs')) {
        $target = Join-Path $InstallRoot $name
        if (Test-Path -LiteralPath $target) {
            try {
                Remove-Item -LiteralPath $target -Recurse -Force
                Write-WorkerLog "Removed $name"
            }
            catch {
                throw ("Could not remove '$target'. Close any running Godot editor or tool and retry. " + $_.Exception.Message)
            }
        }
    }
}

# ---- Agent Sprite Forge skills (optional component) -----------------------------------
#
# Reuses what the instance already has: the pinned portable Python, the portable Git and
# the download cache. It adds only what the skills need - an interpreter copy that can
# hold numpy/Pillow/scipy without touching the build environment, ffmpeg, the skills
# checkout, and the five skill folders in a project.

function Get-SpriteSkillsPaths {
    param([string]$InstallRoot, [string]$ProjectDir = '')

    $root = Join-Path (Join-Path $InstallRoot 'components') 'sprite-skills'
    return [pscustomobject]@{
        Root      = $root
        InstallRoot = $InstallRoot
        Downloads = Join-Path (Join-Path $InstallRoot 'tools') 'downloads'
        Python    = Join-Path $root 'python'
        PythonExe = Join-Path $root 'python\python.exe'
        Ffmpeg    = Join-Path $root 'ffmpeg'
        FfmpegExe = Join-Path $root 'ffmpeg\ffmpeg.exe'
        Repo      = Join-Path $root 'repo'
        Project   = $ProjectDir
        Skills    = if ($ProjectDir) { Join-Path $ProjectDir '.agents\skills' } else { '' }
        Readme    = if ($ProjectDir) { Join-Path $ProjectDir 'SPRITE-FORGE.md' } else { '' }
    }
}

function Get-ProcessOutput {
    param([string]$FilePath, [string[]]$Arguments = @())

    $previousEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $FilePath @Arguments 2>&1
        $code = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousEap
    }
    $lines = @()
    foreach ($item in @($output)) {
        if ($item -is [System.Management.Automation.ErrorRecord]) { $lines += $item.Exception.Message }
        else { $lines += [string]$item }
    }
    return [pscustomobject]@{ Code = $code; Text = $lines }
}

function Ensure-SpritePythonRuntime {
    param($Paths, [string]$ToolsPythonDir)

    if (-not (Test-Path -LiteralPath $Paths.PythonExe -PathType Leaf)) {
        if (-not (Test-Path -LiteralPath (Join-Path $ToolsPythonDir 'python.exe') -PathType Leaf)) {
            throw 'The instance Python runtime is missing, so the sprite component cannot reuse it.'
        }
        Write-WorkerLog 'Copying the instance Python runtime for the sprite component (keeps numpy/Pillow/scipy out of the build environment).'
        Ensure-Directory (Split-Path -Parent $Paths.Python)
        Copy-Item -LiteralPath $ToolsPythonDir -Destination $Paths.Python -Recurse -Force
    }

    $pip = Get-ProcessOutput -FilePath $Paths.PythonExe -Arguments @('-m', 'pip', '--version')
    if ($pip.Code -ne 0) {
        Write-WorkerLog "Bootstrapping pip $($script:PipVersion) from the pinned wheel."
        $wheel = Join-Path $Paths.Downloads 'pip.whl'
        Ensure-Directory $Paths.Downloads
        Invoke-DownloadFile -Url $script:PipWheelUrl -Destination $wheel -Label "pip $($script:PipVersion)" -ExpectedSha256 $script:PipWheelSha256
        Expand-ZipSafe -ArchivePath $wheel -DestinationPath (Join-Path $Paths.Python 'Lib\site-packages')
        Remove-Item -LiteralPath $wheel -Force -ErrorAction SilentlyContinue
        $pip = Get-ProcessOutput -FilePath $Paths.PythonExe -Arguments @('-m', 'pip', '--version')
        if ($pip.Code -ne 0) {
            throw ('pip could not be started in the sprite runtime: ' + ($pip.Text -join ' '))
        }
    }
    Write-WorkerLog ('Sprite runtime pip: ' + (($pip.Text | Select-Object -First 1) -join ' '))
}

function Install-SpritePythonPackages {
    param($Paths, [string]$RequirementsPath)

    if (-not (Test-Path -LiteralPath $RequirementsPath -PathType Leaf)) {
        throw "The Agent Sprite Forge checkout has no requirements.txt at $RequirementsPath."
    }
    # --no-cache-dir: the shared pip cache can stall mid-body on some machines (antivirus,
    # redirected LocalAppData). An installer installs once, so a fresh download is the safer
    # default. --progress-bar off keeps the worker log readable.
    $arguments = @('-m', 'pip', 'install', '--disable-pip-version-check', '--no-input',
        '--no-warn-script-location', '--no-cache-dir', '--progress-bar', 'off',
        '--prefer-binary', '-r', $RequirementsPath)
    try {
        Invoke-LoggedNative -FilePath $Paths.PythonExe -Arguments $arguments -Label 'Installing numpy, Pillow and scipy for the sprite skills' | Out-Null
    }
    catch {
        # A wheel may be missing for this Python version. The skills are still installed and
        # usable with the Agent Sprite Forge installer's own runtime; report and let Repair retry.
        Write-WorkerLog ('Python packages for the sprite skills did not install: ' + $_.Exception.Message) 'WARN'
        return $false
    }
    $probe = Get-ProcessOutput -FilePath $Paths.PythonExe -Arguments @('-c', 'import numpy, PIL, scipy; print(numpy.__version__, PIL.__version__, scipy.__version__)')
    if ($probe.Code -ne 0) {
        Write-WorkerLog ('The sprite packages do not import: ' + ($probe.Text -join ' ')) 'WARN'
        return $false
    }
    Write-WorkerLog ('Sprite packages ready: ' + (($probe.Text | Select-Object -First 1) -join ' '))
    return $true
}

function Install-SpriteFFmpeg {
    param($Paths)

    if (Test-Path -LiteralPath $Paths.FfmpegExe -PathType Leaf) {
        $existing = Get-ProcessOutput -FilePath $Paths.FfmpegExe -Arguments @('-hide_banner', '-version')
        if ($existing.Code -eq 0) { return ([string]($existing.Text | Select-Object -First 1)) }
    }
    Write-WorkerLog "Downloading ffmpeg $($script:FFmpegVersion) for the sprite skills."
    $archive = Join-Path $Paths.Downloads 'ffmpeg.zip'
    Ensure-Directory $Paths.Downloads
    Invoke-DownloadFile -Url $script:FFmpegZipUrl -Destination $archive -Label "ffmpeg $($script:FFmpegVersion)" -ExpectedSha256 $script:FFmpegZipSha256
    $staging = Join-Path $Paths.Root 'ffmpeg-staging'
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
    Expand-ZipTrusted -ArchivePath $archive -DestinationPath $staging -Label 'ffmpeg'
    $bin = ''
    if (Test-Path -LiteralPath (Join-Path $staging 'bin\ffmpeg.exe') -PathType Leaf) {
        $bin = Join-Path $staging 'bin'
    }
    else {
        $candidate = @(Get-ChildItem -LiteralPath $staging -Directory |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'bin\ffmpeg.exe') -PathType Leaf } |
            Select-Object -First 1)
        if ($candidate.Count -gt 0) { $bin = Join-Path $candidate[0].FullName 'bin' }
    }
    if (-not $bin) { throw 'The ffmpeg archive did not contain bin\ffmpeg.exe.' }
    Ensure-Directory $Paths.Ffmpeg
    Copy-Item -Path (Join-Path $bin '*.exe') -Destination $Paths.Ffmpeg -Force
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $archive -Force -ErrorAction SilentlyContinue
    $verify = Get-ProcessOutput -FilePath $Paths.FfmpegExe -Arguments @('-hide_banner', '-version')
    if ($verify.Code -ne 0) { throw 'ffmpeg was unpacked but does not run.' }
    return ([string]($verify.Text | Select-Object -First 1))
}

function Install-SpriteRepository {
    param($Paths, [object]$Git)

    if (Test-Path -LiteralPath $Paths.Repo) { Remove-Item -LiteralPath $Paths.Repo -Recurse -Force }
    Ensure-Directory $Paths.Root
    Invoke-LoggedNative -FilePath $Git.Exe -Arguments @('clone', '--depth', '1', '--filter=blob:none', '--sparse', '--branch', $script:SpriteSkillsRef, '--', $script:SpriteSkillsRepoUrl, $Paths.Repo) -Label "Cloning Agent Sprite Forge ($($script:SpriteSkillsRef))" | Out-Null
    Invoke-LoggedNative -FilePath $Git.Exe -Arguments @('-C', $Paths.Repo, 'sparse-checkout', 'set', '--cone', 'skills', 'shared', 'tools') -Label 'Restricting the sprite checkout to skills, shared and tools' | Out-Null
    $revision = Get-ProcessOutput -FilePath $Git.Exe -Arguments @('-C', $Paths.Repo, 'rev-parse', 'HEAD')
    if ($revision.Code -ne 0) { throw 'The Agent Sprite Forge checkout has no readable revision.' }
    return ([string]($revision.Text | Select-Object -First 1)).Trim()
}

function Install-SpriteSkillsIntoProject {
    param($Paths, [string]$PythonExe)

    $tool = Join-Path $Paths.Repo 'tools\install_skills.py'
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
        throw "The sprite checkout has no tools\install_skills.py at $($Paths.Repo)."
    }
    Ensure-Directory $Paths.Project
    Invoke-LoggedNative -FilePath $PythonExe -Arguments @($tool, '--apply', '--dest', $Paths.Skills) -Label 'Installing the five Agent Sprite Forge skills' | Out-Null
    Invoke-LoggedNative -FilePath $PythonExe -Arguments @($tool, '--check', '--dest', $Paths.Skills) -Label 'Checking the installed sprite skills' | Out-Null
    $count = 0
    foreach ($name in $script:SpriteSkillNames) {
        if (Test-Path -LiteralPath (Join-Path $Paths.Skills (Join-Path $name 'SKILL.md')) -PathType Leaf) { $count++ }
    }
    if ($count -ne $script:SpriteSkillNames.Count) {
        throw "Only $count of $($script:SpriteSkillNames.Count) sprite skills were installed in $($Paths.Skills)."
    }
    return $count
}

function Write-SpriteSkillsReadme {
    param($Paths)

    $text = @"
Agent Sprite Forge skills
=========================

Installed by the Godot Forge installer into this project folder.

Skills        : $($Paths.Skills)
Checkout      : $($Paths.Repo)
Sprite Python : $($Paths.PythonExe)
ffmpeg        : $($Paths.FfmpegExe)

Use them from an agent session opened in this folder:

  Use `$generate2dsprite to make a master still of a fox ranger, side view facing right.
  Show me three takes.

Then:

  Use `$video2dsprite to turn the approved master into idle, run, attack and hurt, and
  export it for Godot.

Image generation needs a route: an API key (OPENAI_API_KEY, GOOGLE_API_KEY, XAI_API_KEY,
ARK_API_KEY or FAL_KEY) or a signed-in Codex/Grok CLI. Without one the skills fall back
to code-drawn art. Video-derived sets need the ffmpeg above.

DSH picks new skills up at the next step of an open session; Claude Code and Codex read
them when a session starts. Run Repair in the Godot Forge installer to reinstall this
component; Uninstall keeps this project folder.
"@
    Write-Utf8NoBom -Path $Paths.Readme -Text ($text -replace "`r`n", "`n")
}

function Install-SpriteSkillsComponent {
    param(
        [object]$Config,
        [string]$InstallRoot,
        [object]$Git,
        [object]$Python
    )

    $project = Get-CanonicalPath ([string](Get-Prop $Config 'spriteProject' ''))
    if ([string]::IsNullOrEmpty($project)) {
        throw 'The sprite skills component needs a project folder.'
    }
    $paths = Get-SpriteSkillsPaths -InstallRoot $InstallRoot -ProjectDir $project
    Ensure-Directory $paths.Root
    Ensure-Directory $project

    Write-WorkerStatus -State 'running' -Percent 92 -Stage 'Sprite skills' -Message 'Reusing the instance Python and Git for the Agent Sprite Forge skills.'

    # The copied interpreter must not see whatever packages this machine installed for its
    # own Python 3.14 (%APPDATA%\Python\Python314\site-packages). Without this the pip
    # bootstrap would silently reuse a user-site pip and numpy could come from anywhere.
    $previousNoUserSite = $env:PYTHONNOUSERSITE
    $previousUtf8 = $env:PYTHONUTF8
    $previousUnbuffered = $env:PYTHONUNBUFFERED
    $env:PYTHONNOUSERSITE = '1'
    $env:PYTHONUTF8 = '1'
    $env:PYTHONUNBUFFERED = '1'
    try {
        $toolsPython = Join-Path (Join-Path $InstallRoot 'tools') 'python'
        Ensure-SpritePythonRuntime -Paths $paths -ToolsPythonDir $toolsPython
        $ffmpegVersion = Install-SpriteFFmpeg -Paths $paths
        $revision = Install-SpriteRepository -Paths $paths -Git $Git
        $packagesOk = Install-SpritePythonPackages -Paths $paths -RequirementsPath (Join-Path $paths.Repo 'requirements.txt')
        $count = Install-SpriteSkillsIntoProject -Paths $paths -PythonExe $paths.PythonExe
        Write-SpriteSkillsReadme -Paths $paths
    }
    finally {
        $env:PYTHONNOUSERSITE = $previousNoUserSite
        $env:PYTHONUTF8 = $previousUtf8
        $env:PYTHONUNBUFFERED = $previousUnbuffered
    }

    Write-WorkerLog "Sprite skills: $count installed in $($paths.Skills); checkout $revision."
    return [pscustomobject]@{
        enabled    = $true
        project    = $project
        skills     = $count
        skillsPath = $paths.Skills
        repo       = $paths.Repo
        revision   = $revision
        python     = $paths.PythonExe
        ffmpeg     = $ffmpegVersion
        packages   = $packagesOk
        readme     = $paths.Readme
    }
}

function Invoke-InstallOrRepair {
    param(
        [object]$Config,
        [ValidateSet('Install', 'Repair')]
        [string]$Action
    )

    $root = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
    $appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
    $port = [int](Get-Prop $Config 'port' 7007)

    Write-WorkerStatus -State 'running' -Percent 2 -Stage 'Preparing' -Message 'Checking paths, disk space, and environment.'
    Write-WorkerLog "Action: $Action"
    Write-WorkerLog "Install directory: $root"
    Write-WorkerLog "App Home: $appHome"
    Write-WorkerLog "AppData: $appData"
    Write-WorkerLog "Debug port: $port"
    Write-WorkerLog "Source: $(Get-RedactedReference ([string](Get-Prop $Config 'sourceUrl' '')))"
    Write-WorkerLog "Upstream: $(Get-RedactedReference ([string](Get-Prop $Config 'upstreamUrl' '')))"

    $free = Get-FreeDiskBytes $root
    if ($free -ge 0 -and $free -lt $script:MinFreeDiskBytes) {
        throw "Not enough free disk space: $(Format-ByteSize $free) available, $(Format-ByteSize $script:MinFreeDiskBytes) required."
    }
    if ($free -ge 0) { Write-WorkerLog "Free disk space: $(Format-ByteSize $free)" }

    if ($Action -eq 'Repair') {
        Invoke-RepairPreparation -Config $Config -InstallRoot $root
    }

    Ensure-Directory $root
    Ensure-Directory (Join-Path $root 'tools\downloads')
    Ensure-Directory (Join-Path $root 'logs')
    Ensure-Directory $appHome
    Ensure-Directory $appData

    Write-InstanceMetadata -Config $Config -Status 'Installing' | Out-Null
    Write-WorkerLog 'Writing recovery launchers before the long-running download/build phase.'
    Write-LaunchersAndDocs -Config $Config -BuildInfo $null -ToolInfo $null | Out-Null

    Write-WorkerStatus -State 'running' -Percent 5 -Stage 'Preparing toolchain' -Message 'Configuring isolated Git and build environment.'

    Set-GitEnvironment -InstallRoot $root
    $git = Ensure-Git -InstallRoot $root
    Set-ToolchainEnvironment -InstallRoot $root -Git $git -Python $null -MinGW $null
    Add-PathPrefix $git.Directory

    Write-WorkerStatus -State 'running' -Percent 12 -Stage 'Fetching source' -Message 'Cloning or importing the Godot source tree.'
    $source = Install-GodotRepository -Config $Config -Git $git -InstallRoot $root

    Write-WorkerStatus -State 'running' -Percent 32 -Stage 'Preparing Python' -Message 'Installing portable Python and SCons inside the instance.'
    $python = Ensure-PortablePython -InstallRoot $root

    Write-WorkerStatus -State 'running' -Percent 46 -Stage 'Preparing compiler' -Message 'Installing the portable MinGW-w64 toolchain.'
    $mingw = Ensure-MinGW -InstallRoot $root

    Set-ToolchainEnvironment -InstallRoot $root -Git $git -Python $python -MinGW $mingw
    Add-PathPrefix (Split-Path -Parent $python.PythonExe)
    Add-PathPrefix (Join-Path $mingw.Prefix 'bin')

    Write-WorkerStatus -State 'running' -Percent 52 -Stage 'Preparing build' -Message 'Checking the toolchain before compilation.'
    $compilerCheck = @(& $mingw.Compiler --version 2>&1)
    if ($LASTEXITCODE -ne 0) { throw 'The portable MinGW compiler failed its pre-build check.' }
    Write-WorkerLog "Compiler: $($compilerCheck[0])"

    $build = Invoke-GodotBuild -InstallRoot $root -Python $python -MinGW $mingw -RepoPath $source.RepoPath
    $build | Add-Member -NotePropertyName Revision -NotePropertyValue $source.Revision -Force

    $spriteInfo = $null
    if ([bool](Get-Prop $Config 'spriteSkills' $false)) {
        $spriteInfo = Install-SpriteSkillsComponent -Config $Config -InstallRoot $root -Git $git -Python $python
    }

    Write-WorkerStatus -State 'running' -Percent 96 -Stage 'Writing launchers' -Message 'Generating Launch.bat, Repair.bat, Uninstall.bat, and configuration.'
    $toolInfo = [pscustomobject]@{
        git = $git.Version
        gitPortable = [bool]$git.Portable
        python = $python.PythonVersion
        scons = $python.SconsVersion
        mingw = $mingw.Version
        mingwAsset = $mingw.Asset
    }
    $configForWrite = $Config
    $configForWrite | Add-Member -NotePropertyName buildOutput -NotePropertyValue $build.RelativePath -Force
    if ($null -ne $spriteInfo) {
        $configForWrite | Add-Member -NotePropertyName spriteSkills -NotePropertyValue $true -Force
        $configForWrite | Add-Member -NotePropertyName spriteProject -NotePropertyValue $spriteInfo.project -Force
        $configForWrite | Add-Member -NotePropertyName spriteRevision -NotePropertyValue $spriteInfo.revision -Force
        $configForWrite | Add-Member -NotePropertyName spriteSkillsCount -NotePropertyValue $spriteInfo.skills -Force
    }
    $snapshot = Write-InstanceMetadata -Config $configForWrite -Status 'Installed' -BuildInfo $build
    $launchers = Write-LaunchersAndDocs -Config $configForWrite -BuildInfo $build -ToolInfo $toolInfo
    Write-InstallManifest -Config $configForWrite -SourceInfo $source -BuildInfo $build -ToolInfo $toolInfo -LauncherInfo $launchers -ComponentInfo $spriteInfo

    $registryOk = Update-InstanceRegistry -Config $configForWrite -Status 'Installed'
    if (-not $registryOk) { Write-WorkerLog 'Installed successfully, but the shared port/instance registry could not be updated.' 'WARN' }

    Write-WorkerLog "Editor: $($build.ExePath)"
    try {
        $downloadDir = Join-Path $root 'tools\downloads'
        if (Test-Path -LiteralPath $downloadDir) {
            Get-ChildItem -LiteralPath $downloadDir -Force | Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
        }
        $buildTemp = Join-Path $root 'tools\temp'
        if (Test-Path -LiteralPath $buildTemp) {
            Get-ChildItem -LiteralPath $buildTemp -Force | Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
        }
        Write-WorkerLog 'Removed download archives and temporary build files.'
    }
    catch {
        Write-WorkerLog ('Could not remove all temporary download/build files: ' + $_.Exception.Message) 'WARN'
    }
    Write-WorkerLog 'Dependencies are confined to the install directory; no global installs or PATH changes were made.'

    return [pscustomobject]@{
        message = if ($Action -eq 'Repair') { 'Repair completed successfully.' } else { 'Installation completed successfully.' }
        installDir = $root
        appHome = $appHome
        appData = $appData
        port = $port
        sourceUrl = [string](Get-Prop $Config 'sourceUrl' '')
        upstreamUrl = [string](Get-Prop $Config 'upstreamUrl' '')
        exePath = $build.ExePath
        repoRevision = $source.Revision
        tools = $toolInfo
        spriteSkills = $spriteInfo
        registryUpdated = $registryOk
        config = $snapshot
    }
}

function Invoke-Uninstall {
    param([object]$Config)

    $root = Get-CanonicalPath ([string](Get-Prop $Config 'installDir' ''))
    $appHome = Get-CanonicalPath ([string](Get-Prop $Config 'appHome' ''))
    $appData = Get-CanonicalPath ([string](Get-Prop $Config 'appData' ''))
    $saved = Read-InstanceConfiguration $root
    if ($null -eq $saved) { throw 'The instance metadata is missing or invalid. Uninstall was cancelled.' }
    if (-not (Test-SamePath ([string](Get-Prop $saved 'appHome' '')) $appHome)) {
        throw 'The saved App Home does not match this instance. Uninstall was cancelled.'
    }

    Write-WorkerStatus -State 'running' -Percent 5 -Stage 'Preparing uninstall' -Message 'Checking for running processes and preserving App Home assets.'
    Assert-NoProcessesRunningFrom $root
    Write-WorkerLog "App Home will be preserved: $appHome"
    Write-WorkerLog 'Uninstall will remove the checkout, portable dependencies, launchers, and instance metadata.'

    $unknownBefore = @(Get-UnknownTopLevelNames $root)
    if ($unknownBefore.Count -gt 0) {
        Write-WorkerLog ('Files not owned by the installer will be preserved: ' + ($unknownBefore -join ', ')) 'WARN'
    }

    Write-WorkerStatus -State 'running' -Percent 25 -Stage 'Removing checkout' -Message 'Deleting the Godot source and portable dependencies.'
    foreach ($name in @('repo', 'tools', 'components', 'bin', '.import-staging', 'logs')) {
        $target = Join-Path $root $name
        if (Test-Path -LiteralPath $target) {
            try {
                Remove-Item -LiteralPath $target -Recurse -Force
                Write-WorkerLog "Removed $name"
            }
            catch {
                throw ("Could not remove '$target'. Close any running Godot editor or tool and retry. " + $_.Exception.Message)
            }
        }
    }

    $appDataRemoved = $false
    if ([bool](Get-Prop $Config 'removeAppData' $false) -and $appData) {
        Write-WorkerStatus -State 'running' -Percent 62 -Stage 'Removing AppData' -Message 'Deleting per-instance editor settings and caches.'
        $local = Get-CanonicalPath $env:LOCALAPPDATA
        if ((Test-PathInside $appData $local) -and -not (Test-OneDrivePath $appData)) {
            try {
                if (Test-Path -LiteralPath $appData) {
                    Remove-Item -LiteralPath $appData -Recurse -Force
                    $appDataRemoved = $true
                    Write-WorkerLog "Removed AppData: $appData"
                }
            }
            catch {
                Write-WorkerLog ("Could not remove AppData: " + $_.Exception.Message) 'WARN'
            }
        }
        else {
            Write-WorkerLog 'AppData removal skipped because the path is not a safe LocalAppData subfolder.' 'WARN'
        }
    }
    else {
        Write-WorkerLog 'Per-instance AppData was intentionally kept.'
    }

    if ($appHome) {
        $homeMarker = Join-Path $appHome '.godot-forge\instance.json'
        if (Test-Path -LiteralPath $homeMarker -PathType Leaf) {
            try {
                $homeConfig = Read-JsonFile $homeMarker
                if ($homeConfig -and (Test-SamePath ([string](Get-Prop $homeConfig 'installDir' '')) $root)) {
                    Remove-Item -LiteralPath $homeMarker -Force
                }
            }
            catch { }
        }
    }

    $registryOk = Remove-InstanceRegistryEntry -InstallDir $root
    if (-not $registryOk) { Write-WorkerLog 'Could not update the shared instance registry.' 'WARN' }

    $unknownAfter = @(Get-UnknownTopLevelNames $root)
    $cleanupScheduled = $false
    if (Test-Path -LiteralPath $root -PathType Container) {
        if ($unknownAfter.Count -eq 0) {
            try {
                Remove-Item -LiteralPath $root -Recurse -Force
                Write-WorkerLog 'Removed the managed install folder and launchers.'
            }
            catch {
                $cleanupScheduled = Schedule-UninstallCleanup -InstallRoot $root -AppHome $appHome
                if ($cleanupScheduled) {
                    Write-WorkerLog 'The launchers are still in use; final folder removal was scheduled.'
                }
                else {
                    Write-WorkerLog ("The install folder could not be removed: " + $_.Exception.Message) 'WARN'
                }
            }
        }
        else {
            Write-WorkerStatus -State 'running' -Percent 82 -Stage 'Finalizing' -Message 'Preserving files not owned by the installer.'
            foreach ($name in @('engine', 'components', 'Launch.bat', 'Repair.bat', 'Uninstall.bat', 'README.txt', 'manifest.json', 'instance.json')) {
                $target = Join-Path $root $name
                if (Test-Path -LiteralPath $target) {
                    try {
                        Remove-Item -LiteralPath $target -Recurse -Force
                        Write-WorkerLog "Removed $name"
                    }
                    catch {
                        Write-WorkerLog ("Could not remove the managed item '$target': " + $_.Exception.Message) 'WARN'
                    }
                }
            }
            Write-WorkerLog ('The install folder was kept because it contains files not owned by the installer: ' + ($unknownAfter -join ', ')) 'WARN'
        }
    }

    Write-WorkerLog 'Uninstall completed. App Home assets were not removed.'
    return [pscustomobject]@{
        message = 'Uninstall completed. The App Home and its assets were preserved.'
        installDir = $root
        appHome = $appHome
        appData = $appData
        port = [int](Get-Prop $Config 'port' 7007)
        sourceUrl = [string](Get-Prop $Config 'sourceUrl' '')
        upstreamUrl = [string](Get-Prop $Config 'upstreamUrl' '')
        appDataRemoved = $appDataRemoved
        unknownFilesPreserved = @($unknownAfter)
        cleanupScheduled = $cleanupScheduled
        registryUpdated = $registryOk
    }
}

function Schedule-UninstallCleanup {
    param(
        [string]$InstallRoot,
        [string]$AppHome
    )

    try {
        $token = [Guid]::NewGuid().ToString('N')
        $tokenPath = Join-Path $InstallRoot '.godot-forge-cleanup'
        Write-Utf8NoBom -Path $tokenPath -Text $token
        $temp = Get-SafeTempDirectory
        $cleanupScript = Join-Path $temp ('cleanup-' + $token + '.ps1')
        $body = @'
Start-Sleep -Seconds 2
$root = $env:GODOT_FORGE_CLEANUP_ROOT
$tokenPath = Join-Path $root '.godot-forge-cleanup'
$expected = $env:GODOT_FORGE_CLEANUP_TOKEN
$logDir = $env:GODOT_FORGE_CLEANUP_LOG_DIR
$logFile = Join-Path $logDir ('cleanup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
try {
    if (Test-Path -LiteralPath $tokenPath -PathType Leaf) {
        $actual = (Get-Content -LiteralPath $tokenPath -Raw).Trim()
        if ($actual -eq $expected) {
            Remove-Item -LiteralPath $root -Recurse -Force
            [IO.Directory]::CreateDirectory($logDir) | Out-Null
            [IO.File]::AppendAllText($logFile, "Removed $root`r`n")
        }
    }
}
catch {
    try {
        [IO.Directory]::CreateDirectory($logDir) | Out-Null
        [IO.File]::AppendAllText($logFile, "Cleanup failed: " + $_.Exception.Message + "`r`n")
    } catch { }
}
finally {
    Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
}
'@
        Write-Utf8NoBom -Path $cleanupScript -Text $body
        $logDir = Join-Path $AppHome '.godot-forge\logs'
        $previous = @{
            Root = $env:GODOT_FORGE_CLEANUP_ROOT
            Token = $env:GODOT_FORGE_CLEANUP_TOKEN
            LogDir = $env:GODOT_FORGE_CLEANUP_LOG_DIR
        }
        $env:GODOT_FORGE_CLEANUP_ROOT = $InstallRoot
        $env:GODOT_FORGE_CLEANUP_TOKEN = $token
        $env:GODOT_FORGE_CLEANUP_LOG_DIR = $logDir
        Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList @(
            '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $cleanupScript + '"')
        ) -WindowStyle Hidden | Out-Null
        return $true
    }
    catch {
        return $false
    }
    finally {
        $env:GODOT_FORGE_CLEANUP_ROOT = $previous.Root
        $env:GODOT_FORGE_CLEANUP_TOKEN = $previous.Token
        $env:GODOT_FORGE_CLEANUP_LOG_DIR = $previous.LogDir
    }
}

function Invoke-WorkerJob {
    param([object]$Job)

    $action = [string](Get-Prop $Job 'action' 'Install')
    $exitCode = 1
    $config = $null
    $actionResult = $null
    $failureMessage = ''

    try {
        Initialize-WorkerLogging -LogPath ([string](Get-Prop $Job 'logPath' '')) -StatusPath ([string](Get-Prop $Job 'statusPath' '')) -ResultPath ([string](Get-Prop $Job 'resultPath' ''))
        $script:WorkerContext.Job = $Job
        Write-WorkerStatus -State 'starting' -Percent 0 -Stage 'Starting' -Message "Starting $action."
        Write-WorkerLog "$($script:AppName) $($script:InstallerVersion)"
        Write-WorkerLog "Windows PowerShell $($PSVersionTable.PSVersion)"
        Write-WorkerLog "Action: $action"
        Write-WorkerLog "Working directory: $(Get-Location)"

        $configPath = [string](Get-Prop $Job 'configPath' '')
        $config = Read-JsonFile $configPath
        if ($null -eq $config) { throw 'The installer configuration could not be read.' }
        $script:WorkerContext.Config = $config

        $validation = Test-InstallerConfiguration -Config $config -Action $action -IgnoreRegistry:($action -eq 'Uninstall')
        if ($validation.Errors.Count -gt 0) {
            throw ('Configuration validation failed: ' + ($validation.Errors -join ' '))
        }
        foreach ($warning in $validation.Warnings) { Write-WorkerLog $warning 'WARN' }

        if ($action -in @('Install', 'Repair')) {
            $actionResult = Invoke-InstallOrRepair -Config $config -Action $action
        }
        elseif ($action -eq 'Uninstall') {
            $actionResult = Invoke-Uninstall -Config $config
        }
        else {
            throw "Unknown action: $action"
        }

        if ($null -eq $actionResult) { throw 'The setup action returned no result.' }
        Write-WorkerLog $actionResult.message
        $archive = Copy-WorkerLogArchive -Config $config -Action $action -Uninstall:($action -eq 'Uninstall')

        $result = [pscustomobject]@{
            managedBy = $script:AppName
            success = $true
            action = $action
            message = [string]$actionResult.message
            installDir = [string](Get-Prop $actionResult 'installDir' '')
            appHome = [string](Get-Prop $actionResult 'appHome' '')
            appData = [string](Get-Prop $actionResult 'appData' '')
            port = [int](Get-Prop $actionResult 'port' 0)
            sourceUrl = [string](Get-Prop $actionResult 'sourceUrl' '')
            upstreamUrl = [string](Get-Prop $actionResult 'upstreamUrl' '')
            exePath = [string](Get-Prop $actionResult 'exePath' '')
            repoRevision = [string](Get-Prop $actionResult 'repoRevision' '')
            appDataRemoved = [bool](Get-Prop $actionResult 'appDataRemoved' $false)
            unknownFilesPreserved = @(Get-Prop $actionResult 'unknownFilesPreserved' @())
            cleanupScheduled = [bool](Get-Prop $actionResult 'cleanupScheduled' $false)
            registryUpdated = [bool](Get-Prop $actionResult 'registryUpdated' $false)
            logPath = $archive
            workingLogPath = $script:WorkerContext.LogPath
            finishedAt = Get-IsoNow
        }
        Write-WorkerResult $result
        Write-WorkerStatus -State 'success' -Percent 100 -Stage 'Complete' -Message $result.message
        $exitCode = 0
    }
    catch {
        $failureMessage = $_.Exception.Message
        Write-WorkerLog ('ERROR: ' + $failureMessage) 'ERROR'
        if ($_.ScriptStackTrace) { Write-WorkerLog $_.ScriptStackTrace 'ERROR' }
        $archive = ''
        if ($config) {
            try { $archive = Copy-WorkerLogArchive -Config $config -Action $action -Uninstall:($action -eq 'Uninstall') } catch { }
        }
        $result = [pscustomobject]@{
            managedBy = $script:AppName
            success = $false
            action = $action
            message = $failureMessage
            installDir = if ($config) { [string](Get-Prop $config 'installDir' '') } else { '' }
            appHome = if ($config) { [string](Get-Prop $config 'appHome' '') } else { '' }
            appData = if ($config) { [string](Get-Prop $config 'appData' '') } else { '' }
            port = if ($config) { [int](Get-Prop $config 'port' 0) } else { 0 }
            sourceUrl = if ($config) { [string](Get-Prop $config 'sourceUrl' '') } else { '' }
            upstreamUrl = if ($config) { [string](Get-Prop $config 'upstreamUrl' '') } else { '' }
            exePath = ''
            repoRevision = ''
            appDataRemoved = $false
            unknownFilesPreserved = @()
            cleanupScheduled = $false
            registryUpdated = $false
            logPath = $archive
            workingLogPath = $script:WorkerContext.LogPath
            error = $failureMessage
            finishedAt = Get-IsoNow
        }
        Write-WorkerResult $result
        Write-WorkerStatus -State 'failed' -Percent $script:WorkerContext.CurrentPercent -Stage 'Failed' -Message $failureMessage
        $exitCode = 1
    }
    finally {
        Close-WorkerLogging
    }

    return $exitCode
}

function Invoke-WorkerEntry {
    $jobPath = [string]$env:GODOT_FORGE_WORKER_JOB
    if ([string]::IsNullOrWhiteSpace($jobPath) -or -not (Test-Path -LiteralPath $jobPath -PathType Leaf)) {
        return 1
    }
    try {
        $job = Read-JsonFile $jobPath
        if ($null -eq $job) { return 1 }
        return (Invoke-WorkerJob -Job $job)
    }
    catch {
        return 1
    }
}


Add-Type -AssemblyName System.Drawing | Out-Null

$script:UiState = @{
    Form = $null
    Pages = @()
    CurrentPage = 0
    StepNumbers = @()
    StepTitles = @()
    StepSubtitles = @()
    SelectedAction = 'Install'
    UpdatingAction = $false
    ActionRadios = @{}
    ActionCards = @{}
    Fields = @{}
    BrowseButtons = @{}
    FormSections = @()
    LoadedConfig = $null
    InstallDefaults = $null
    WorkerProcess = $null
    WorkerBusy = $false
    WorkerCompleted = $false
    WorkerSuccess = $false
    WorkerCanceled = $false
    WorkerResult = $null
    WorkerStatus = $null
    WorkerStartedAt = $null
    JobDir = ''
    ConfigPath = ''
    LogPath = ''
    StatusPath = ''
    ResultPath = ''
    StdOutPath = ''
    StdErrPath = ''
    LogReader = $null
    LogStream = $null
    Timer = $null
    Closing = $false
    FromWrapper = $false
    SmokeMode = $false
}

$script:ColorBg = [Drawing.Color]::FromArgb(245, 247, 245)
$script:ColorCard = [Drawing.Color]::White
$script:ColorInk = [Drawing.Color]::FromArgb(20, 34, 27)
$script:ColorMuted = [Drawing.Color]::FromArgb(95, 111, 103)
$script:ColorAccent = [Drawing.Color]::FromArgb(47, 125, 91)
$script:ColorAccentDark = [Drawing.Color]::FromArgb(28, 83, 60)
$script:ColorSuccess = [Drawing.Color]::FromArgb(35, 114, 76)
$script:ColorWarning = [Drawing.Color]::FromArgb(156, 96, 14)
$script:ColorWarningBg = [Drawing.Color]::FromArgb(255, 248, 231)
$script:ColorError = [Drawing.Color]::FromArgb(166, 58, 51)
$script:ColorErrorBg = [Drawing.Color]::FromArgb(253, 237, 235)
$script:ColorBorder = [Drawing.Color]::FromArgb(218, 228, 221)
$script:ColorSidebar = [Drawing.Color]::FromArgb(16, 42, 31)
$script:ColorSidebarMuted = [Drawing.Color]::FromArgb(154, 188, 170)
$script:ColorSoftGreen = [Drawing.Color]::FromArgb(238, 247, 241)
$script:ColorFieldLocked = [Drawing.Color]::FromArgb(241, 245, 242)

function Initialize-UiTheme {
    Add-Type -AssemblyName System.Windows.Forms | Out-Null
    Add-Type -AssemblyName System.Drawing | Out-Null
    try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
    try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }
}

function New-UiFont {
    param(
        [double]$Size = 9.75,
        [switch]$Bold,
        [string]$Family = 'Segoe UI'
    )
    $style = [Drawing.FontStyle]::Regular
    if ($Bold) { $style = [Drawing.FontStyle]::Bold }
    return New-Object Drawing.Font($Family, [single]$Size, $style, [Drawing.GraphicsUnit]::Point)
}

function New-UiLabel {
    param(
        [string]$Text = '',
        [double]$Size = 9.75,
        [Drawing.Color]$Color = $script:ColorInk,
        [switch]$Bold,
        [string]$Align = 'MiddleLeft'
    )
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.AutoSize = $false
    $label.Font = New-UiFont -Size $Size -Bold:$Bold
    $label.ForeColor = $Color
    $label.BackColor = [Drawing.Color]::Transparent
    $label.TextAlign = $Align
    $label.Margin = New-Object System.Windows.Forms.Padding(0)
    return $label
}

function New-UiButton {
    param(
        [string]$Text,
        [switch]$Primary,
        [switch]$Small
    )
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $button.UseVisualStyleBackColor = $false
    $button.Cursor = [System.Windows.Forms.Cursors]::Hand
    $button.Font = New-UiFont -Size $(if ($Small) { 8.75 } else { 9.5 }) -Bold:$Primary
    $button.Height = if ($Small) { 30 } else { 38 }
    $button.Margin = New-Object System.Windows.Forms.Padding(0)
    $button.FlatAppearance.BorderSize = 1
    if ($Primary) {
        $button.BackColor = $script:ColorAccent
        $button.ForeColor = [Drawing.Color]::White
        $button.FlatAppearance.BorderColor = $script:ColorAccent
        $button.FlatAppearance.MouseOverBackColor = $script:ColorAccentDark
        $button.FlatAppearance.MouseDownBackColor = $script:ColorAccentDark
    }
    else {
        $button.BackColor = [Drawing.Color]::White
        $button.ForeColor = $script:ColorInk
        $button.FlatAppearance.BorderColor = $script:ColorBorder
        $button.FlatAppearance.MouseOverBackColor = $script:ColorSoftGreen
        $button.FlatAppearance.MouseDownBackColor = [Drawing.Color]::FromArgb(226, 239, 231)
    }
    return $button
}

function New-UiTextBox {
    $box = New-Object System.Windows.Forms.TextBox
    $box.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $box.Font = New-UiFont -Size 9.75
    $box.BackColor = [Drawing.Color]::White
    $box.ForeColor = $script:ColorInk
    $box.Margin = New-Object System.Windows.Forms.Padding(0, 6, 10, 5)
    return $box
}

function Add-UiRowStyle {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [double]$Height,
        [System.Windows.Forms.SizeType]$SizeType = [System.Windows.Forms.SizeType]::Absolute
    )
    $style = New-Object System.Windows.Forms.RowStyle
    $style.SizeType = $SizeType
    if ($SizeType -eq [System.Windows.Forms.SizeType]::Absolute) { $style.Height = [single]$Height }
    [void]$Table.RowStyles.Add($style)
    $Table.RowCount = $Table.RowCount + 1
}

function Add-UiControl {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [System.Windows.Forms.Control]$Control,
        [int]$Row,
        [int]$Column,
        [int]$ColumnSpan = 1
    )
    $Table.Controls.Add($Control, $Column, $Row)
    if ($ColumnSpan -gt 1) { $Table.SetColumnSpan($Control, $ColumnSpan) }
}

function Add-UiSectionHeader {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$Title,
        [string]$Subtitle
    )
    Add-UiRowStyle -Table $Table -Height 28
    $titleLabel = New-UiLabel -Text $Title -Size 11.5 -Bold -Color $script:ColorInk
    $titleLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $titleLabel.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 2)
    Add-UiControl -Table $Table -Control $titleLabel -Row ($Table.RowCount - 1) -Column 0 -ColumnSpan 3

    Add-UiRowStyle -Table $Table -Height 22
    $subLabel = New-UiLabel -Text $Subtitle -Size 8.75 -Color $script:ColorMuted
    $subLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $subLabel.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    Add-UiControl -Table $Table -Control $subLabel -Row ($Table.RowCount - 1) -Column 0 -ColumnSpan 3
}

function New-UiSection {
    param(
        [string]$Title,
        [string]$Subtitle,
        [int]$Width = 780
    )
    $table = New-Object System.Windows.Forms.TableLayoutPanel
    $table.ColumnCount = 3
    $table.RowCount = 0
    $table.AutoSize = $true
    $table.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $table.BackColor = [Drawing.Color]::FromArgb(252, 253, 252)
    $table.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 14)
    $table.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 14)
    $table.Width = $Width
    $table.MinimumSize = New-Object Drawing.Size($Width, 0)
    $table.GrowStyle = [System.Windows.Forms.TableLayoutPanelGrowStyle]::AddRows
    $col1 = New-Object System.Windows.Forms.ColumnStyle
    $col1.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $col1.Width = 148
    [void]$table.ColumnStyles.Add($col1)
    $col2 = New-Object System.Windows.Forms.ColumnStyle
    $col2.SizeType = [System.Windows.Forms.SizeType]::Percent
    $col2.Width = 100
    [void]$table.ColumnStyles.Add($col2)
    $col3 = New-Object System.Windows.Forms.ColumnStyle
    $col3.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $col3.Width = 112
    [void]$table.ColumnStyles.Add($col3)
    $table.Add_Paint({
        param($sender, $eventArgs)
        $pen = New-Object Drawing.Pen($script:ColorBorder, 1)
        $eventArgs.Graphics.DrawRectangle($pen, 0, 0, $sender.Width - 1, $sender.Height - 1)
        $pen.Dispose()
    })
    Add-UiSectionHeader -Table $table -Title $Title -Subtitle $Subtitle
    return $table
}

function Add-UiFormField {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$LabelText,
        [System.Windows.Forms.Control]$Control,
        [System.Windows.Forms.Control]$Button = $null,
        [double]$Height = 38
    )
    Add-UiRowStyle -Table $Table -Height $Height
    $row = $Table.RowCount - 1
    $label = New-UiLabel -Text $LabelText -Size 9 -Color $script:ColorMuted
    $label.Dock = [System.Windows.Forms.DockStyle]::Fill
    $label.Margin = New-Object System.Windows.Forms.Padding(0, 6, 10, 4)
    Add-UiControl -Table $Table -Control $label -Row $row -Column 0
    $Control.Dock = [System.Windows.Forms.DockStyle]::Fill
    Add-UiControl -Table $Table -Control $Control -Row $row -Column 1
    if ($null -ne $Button) {
        $Button.Dock = [System.Windows.Forms.DockStyle]::Fill
        $Button.Margin = New-Object System.Windows.Forms.Padding(0, 5, 0, 5)
        Add-UiControl -Table $Table -Control $Button -Row $row -Column 2
    }
    else {
        $filler = New-UiLabel -Text '' -Size 8
        Add-UiControl -Table $Table -Control $filler -Row $row -Column 2
    }
}

function Add-UiHint {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$Text,
        [double]$Height = 30,
        [Drawing.Color]$Color = $script:ColorMuted
    )
    Add-UiRowStyle -Table $Table -Height $Height
    $row = $Table.RowCount - 1
    $label = New-UiLabel -Text $Text -Size 8.5 -Color $Color
    $label.Dock = [System.Windows.Forms.DockStyle]::Fill
    $label.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 4)
    Add-UiControl -Table $Table -Control $label -Row $row -Column 0 -ColumnSpan 3
    return $label
}

function New-WizardPage {
    param(
        [string]$Eyebrow,
        [string]$Title,
        [string]$Subtitle
    )
    $page = New-Object System.Windows.Forms.Panel
    $page.Dock = [System.Windows.Forms.DockStyle]::Fill
    $page.BackColor = $script:ColorCard
    $page.Visible = $false

    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 2
    $layout.BackColor = $script:ColorCard
    $rowHeader = New-Object System.Windows.Forms.RowStyle
    $rowHeader.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $rowHeader.Height = 106
    [void]$layout.RowStyles.Add($rowHeader)
    $rowBody = New-Object System.Windows.Forms.RowStyle
    $rowBody.SizeType = [System.Windows.Forms.SizeType]::Percent
    $rowBody.Height = 100
    [void]$layout.RowStyles.Add($rowBody)

    $header = New-Object System.Windows.Forms.Panel
    $header.Dock = [System.Windows.Forms.DockStyle]::Fill
    $header.BackColor = $script:ColorCard
    $header.Padding = New-Object System.Windows.Forms.Padding(30, 20, 30, 0)
    $eyebrowLabel = New-UiLabel -Text $Eyebrow -Size 8.5 -Bold -Color $script:ColorAccent
    $eyebrowLabel.Location = New-Object Drawing.Point(30, 20)
    $eyebrowLabel.Size = New-Object Drawing.Size(600, 18)
    $titleLabel = New-UiLabel -Text $Title -Size 21 -Bold -Color $script:ColorInk
    $titleLabel.Location = New-Object Drawing.Point(30, 38)
    $titleLabel.Size = New-Object Drawing.Size(760, 40)
    $titleLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $subLabel = New-UiLabel -Text $Subtitle -Size 9.5 -Color $script:ColorMuted
    $subLabel.Location = New-Object Drawing.Point(30, 78)
    $subLabel.Size = New-Object Drawing.Size(760, 22)
    $subLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $header.Controls.Add($eyebrowLabel)
    $header.Controls.Add($titleLabel)
    $header.Controls.Add($subLabel)

    $body = New-Object System.Windows.Forms.Panel
    $body.Dock = [System.Windows.Forms.DockStyle]::Fill
    $body.BackColor = $script:ColorCard
    $body.Padding = New-Object System.Windows.Forms.Padding(30, 0, 30, 18)

    $layout.Controls.Add($header, 0, 0)
    $layout.Controls.Add($body, 0, 1)
    $page.Controls.Add($layout)

    return [pscustomobject]@{
        Page = $page
        Header = $header
        Body = $body
        EyebrowLabel = $eyebrowLabel
        TitleLabel = $titleLabel
        SubtitleLabel = $subLabel
    }
}

function New-ActionCard {
    param(
        [string]$Action,
        [string]$Title,
        [string]$Description,
        [int]$Index
    )
    $card = New-Object System.Windows.Forms.Panel
    $card.Dock = [System.Windows.Forms.DockStyle]::Fill
    $card.BackColor = [Drawing.Color]::FromArgb(250, 252, 250)
    $card.Margin = if ($Index -lt 2) { New-Object System.Windows.Forms.Padding(0, 0, 12, 0) } else { New-Object System.Windows.Forms.Padding(0) }
    $card.Cursor = [System.Windows.Forms.Cursors]::Hand
    $card.Tag = $Action

    $radio = New-Object System.Windows.Forms.RadioButton
    $radio.Text = $Title
    $radio.Font = New-UiFont -Size 14 -Bold
    $radio.ForeColor = $script:ColorInk
    $radio.BackColor = [Drawing.Color]::Transparent
    $radio.AutoSize = $false
    $radio.Size = New-Object Drawing.Size(270, 32)
    $radio.Location = New-Object Drawing.Point(18, 18)
    $radio.Tag = $Action
    $radio.Cursor = [System.Windows.Forms.Cursors]::Hand
    $radio.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
    $radio.Add_CheckedChanged({
        if ($this.Checked) { Set-UiAction -Action ([string]$this.Tag) }
    })

    $desc = New-UiLabel -Text $Description -Size 9 -Color $script:ColorMuted
    $desc.Location = New-Object Drawing.Point(18, 58)
    $desc.Size = New-Object Drawing.Size(220, 106)
    $desc.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $desc.Name = 'ActionDescription'

    $select = New-UiLabel -Text 'SELECT' -Size 8 -Bold -Color $script:ColorAccent
    $select.Location = New-Object Drawing.Point(18, 172)
    $select.Size = New-Object Drawing.Size(80, 18)

    $card.Controls.Add($radio)
    $card.Controls.Add($desc)
    $card.Controls.Add($select)
    $card.Add_Click({ Set-UiAction -Action ([string]$this.Tag) })
    $desc.Add_Click({ Set-UiAction -Action ([string]$this.Tag) })
    $card.Add_Resize({
        param($sender, $eventArgs)
        $description = $sender.Controls | Where-Object { $_.Name -eq 'ActionDescription' } | Select-Object -First 1
        if ($null -ne $description) {
            $description.Width = [Math]::Max(150, $sender.ClientSize.Width - 36)
        }
    })
    $card.Add_Paint({
        param($sender, $eventArgs)
        $selected = ($script:UiState.SelectedAction -eq [string]$sender.Tag)
        $borderColor = if ($selected) { $script:ColorAccent } else { $script:ColorBorder }
        $pen = New-Object Drawing.Pen($borderColor, $(if ($selected) { 2 } else { 1 }))
        $eventArgs.Graphics.DrawRectangle($pen, 0, 0, $sender.Width - 1, $sender.Height - 1)
        if ($selected) {
            $brush = New-Object Drawing.SolidBrush($script:ColorAccent)
            $eventArgs.Graphics.FillRectangle($brush, 0, 0, 5, $sender.Height)
            $brush.Dispose()
        }
        $pen.Dispose()
    })

    $script:UiState.ActionRadios[$Action] = $radio
    $script:UiState.ActionCards[$Action] = $card
    return @{ Card = $card; Radio = $radio; SelectLabel = $select }
}

function New-ActionPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 1 OF 5' -Title 'Choose an action' -Subtitle 'Install a new isolated Godot build, repair an existing build, or remove one cleanly.'
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 3
    $layout.BackColor = $script:ColorCard
    $cardsRow = New-Object System.Windows.Forms.RowStyle
    $cardsRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $cardsRow.Height = 220
    [void]$layout.RowStyles.Add($cardsRow)
    $infoRow = New-Object System.Windows.Forms.RowStyle
    $infoRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $infoRow.Height = 104
    [void]$layout.RowStyles.Add($infoRow)
    $fillRow = New-Object System.Windows.Forms.RowStyle
    $fillRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $fillRow.Height = 100
    [void]$layout.RowStyles.Add($fillRow)

    $cards = New-Object System.Windows.Forms.TableLayoutPanel
    $cards.Dock = [System.Windows.Forms.DockStyle]::Fill
    $cards.ColumnCount = 3
    $cards.RowCount = 1
    for ($i = 0; $i -lt 3; $i++) {
        $col = New-Object System.Windows.Forms.ColumnStyle
        $col.SizeType = [System.Windows.Forms.SizeType]::Percent
        $col.Width = [single](100 / 3)
        [void]$cards.ColumnStyles.Add($col)
    }
    $row = New-Object System.Windows.Forms.RowStyle
    $row.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $row.Height = 204
    [void]$cards.RowStyles.Add($row)
    $installCard = New-ActionCard -Action 'Install' -Index 0 -Title 'Install' -Description 'Clone or import a Godot fork, install local build tools, and compile the editor here.'
    $repairCard = New-ActionCard -Action 'Repair' -Index 1 -Title 'Repair' -Description 'Keep App Home projects, reinstall the checkout and tools, then rebuild this instance.'
    $uninstallCard = New-ActionCard -Action 'Uninstall' -Index 2 -Title 'Uninstall' -Description 'Remove the checkout, local dependencies, and launchers. App Home projects are kept.'
    [void]$cards.Controls.Add($installCard.Card, 0, 0)
    [void]$cards.Controls.Add($repairCard.Card, 1, 0)
    [void]$cards.Controls.Add($uninstallCard.Card, 2, 0)

    $info = New-Object System.Windows.Forms.Panel
    $info.Dock = [System.Windows.Forms.DockStyle]::Fill
    $info.BackColor = $script:ColorSoftGreen
    $info.Margin = New-Object System.Windows.Forms.Padding(0, 14, 0, 0)
    $info.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 12)
    $infoLabel = New-UiLabel -Text 'ONEDRIVE GUARD' -Size 8.5 -Bold -Color $script:ColorAccent
    $infoLabel.Location = New-Object Drawing.Point(16, 12)
    $infoLabel.Size = New-Object Drawing.Size(240, 18)
    $infoBody = New-UiLabel -Text 'Every installer-managed file stays outside OneDrive. The wizard rejects OneDrive destinations, and temporary files/caches are redirected to local folders. Only the three paths you explicitly choose are written.' -Size 9 -Color $script:ColorMuted
    $infoBody.Location = New-Object Drawing.Point(16, 32)
    $infoBody.Size = New-Object Drawing.Size(740, 48)
    $infoBody.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $infoBody.Name = 'OneDriveBody'
    $info.Controls.Add($infoLabel)
    $info.Controls.Add($infoBody)
    $info.Add_Resize({
        param($sender, $eventArgs)
        $body = $sender.Controls | Where-Object { $_.Name -eq 'OneDriveBody' } | Select-Object -First 1
        if ($null -ne $body) {
            $body.Width = [Math]::Max(300, $sender.ClientSize.Width - 32)
            $body.Height = [Math]::Max(32, $sender.ClientSize.Height - 38)
        }
    })

    $layout.Controls.Add($cards, 0, 0)
    $layout.Controls.Add($info, 0, 1)
    $pageInfo.Body.Controls.Add($layout)
    return $pageInfo
}

function New-ConfigPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 2 OF 5' -Title 'Configure this instance' -Subtitle 'Each fork/import gets its own install directory, App Home, AppData folder, and debug port.'
    $flow = New-Object System.Windows.Forms.FlowLayoutPanel
    $flow.Dock = [System.Windows.Forms.DockStyle]::Fill
    $flow.AutoScroll = $true
    $flow.FlowDirection = [System.Windows.Forms.FlowDirection]::TopDown
    $flow.WrapContents = $false
    $flow.BackColor = $script:ColorCard
    $flow.Padding = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
    $pageInfo.Body.Controls.Add($flow)

    $dest = New-UiSection -Title 'Destinations' -Subtitle 'All three paths must be distinct and outside OneDrive.'
    $installBox = New-UiTextBox
    $installBrowse = New-UiButton -Text 'Browse...' -Small
    $installBrowse.Tag = 'InstallDir'
    Add-UiFormField -Table $dest -LabelText 'Install directory' -Control $installBox -Button $installBrowse

    $appHomeBox = New-UiTextBox
    $appHomeBrowse = New-UiButton -Text 'Browse...' -Small
    $appHomeBrowse.Tag = 'AppHome'
    Add-UiFormField -Table $dest -LabelText 'App Home (projects)' -Control $appHomeBox -Button $appHomeBrowse

    $appDataBox = New-UiTextBox
    $appDataBrowse = New-UiButton -Text 'Browse...' -Small
    $appDataBrowse.Tag = 'AppData'
    Add-UiFormField -Table $dest -LabelText 'AppData Local folder' -Control $appDataBox -Button $appDataBrowse

    $destHint = Add-UiHint -Table $dest -Text 'App Home holds your projects/assets and is preserved by Repair and Uninstall. AppData holds isolated editor settings, user:// data, and caches. The installer never uses a shared Godot AppData folder.' -Height 44
    Add-UiRowStyle -Table $dest -Height 24
    $configState = New-UiLabel -Text 'No saved instance loaded.' -Size 8.5 -Color $script:ColorMuted
    $configState.Dock = [System.Windows.Forms.DockStyle]::Fill
    $configState.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 2)
    Add-UiControl -Table $dest -Control $configState -Row ($dest.RowCount - 1) -Column 0 -ColumnSpan 3

    $repo = New-UiSection -Title 'Repository sources' -Subtitle 'The fork is cloned unless an imported folder/archive is provided.'
    $upstreamBox = New-UiTextBox
    Add-UiFormField -Table $repo -LabelText 'Upstream repo URL' -Control $upstreamBox
    $sourceBox = New-UiTextBox
    Add-UiFormField -Table $repo -LabelText 'Fork repo URL' -Control $sourceBox
    $importedBox = New-UiTextBox
    $importedBrowse = New-UiButton -Text 'Zip...' -Small
    $importedBrowse.Tag = 'Imported'
    Add-UiFormField -Table $repo -LabelText 'Imported repo / .zip' -Control $importedBox -Button $importedBrowse
    $branchBox = New-UiTextBox
    Add-UiFormField -Table $repo -LabelText 'Branch or tag' -Control $branchBox
    Add-UiHint -Table $repo -Text 'Imported source takes priority over the fork. It may be a local folder, a .zip archive, or a Git URL. Branch/tag is used for Git clones only; leave it blank for the default branch.' -Height 40

    $port = New-UiSection -Title 'Instance port' -Subtitle 'Used by the Godot editor debug server so instances can run side by side.'
    $portNumeric = New-Object System.Windows.Forms.NumericUpDown
    $portNumeric.Minimum = 1024
    $portNumeric.Maximum = 65535
    $portNumeric.Value = 7007
    $portNumeric.Font = New-UiFont -Size 10
    $portNumeric.Width = 130
    $portNumeric.Margin = New-Object System.Windows.Forms.Padding(0, 6, 10, 5)
    $autoPort = New-UiButton -Text 'Auto-detect' -Small
    Add-UiFormField -Table $port -LabelText 'Debug TCP port' -Control $portNumeric -Button $autoPort
    Add-UiHint -Table $port -Text 'Choose any free TCP port from 1024 to 65535. The auto-detect button skips ports reserved by other Godot Forge instances and ports currently in use.' -Height 36

    $safety = New-UiSection -Title 'Safety and layout' -Subtitle 'No global installs, no PATH changes, and no forced OneDrive writes.'
    $safetyNote = Add-UiHint -Table $safety -Text '' -Height 44
    $removeData = New-Object System.Windows.Forms.CheckBox
    $removeData.Text = 'Also remove this instance''s AppData folder (editor settings, caches, and user:// project data). App Home is always kept.'
    $removeData.Font = New-UiFont -Size 9
    $removeData.ForeColor = $script:ColorInk
    $removeData.AutoSize = $true
    $removeData.Margin = New-Object System.Windows.Forms.Padding(0, 4, 0, 6)
    $removeData.Checked = $false
    Add-UiRowStyle -Table $safety -Height 30
    $removeRow = $safety.RowCount - 1
    Add-UiControl -Table $safety -Control $removeData -Row $removeRow -Column 0 -ColumnSpan 3

    $sprite = New-UiSection -Title 'Agent Sprite Forge skills (optional)' -Subtitle 'Five agent skills for 2D sprites, maps and FX. Reuses this instance''s Python and Git; adds ffmpeg once.'
    $spriteCheck = New-Object System.Windows.Forms.CheckBox
    $spriteCheck.Text = 'Install the sprite and map skills, their sprite runtime, and ffmpeg (about 300 MB extra on the first install).'
    $spriteCheck.Font = New-UiFont -Size 9
    $spriteCheck.ForeColor = $script:ColorInk
    $spriteCheck.AutoSize = $true
    $spriteCheck.Margin = New-Object System.Windows.Forms.Padding(0, 4, 0, 6)
    $spriteCheck.Checked = $false
    Add-UiRowStyle -Table $sprite -Height 30
    Add-UiControl -Table $sprite -Control $spriteCheck -Row ($sprite.RowCount - 1) -Column 0 -ColumnSpan 3

    $spriteProjectBox = New-UiTextBox
    $spriteProjectBrowse = New-UiButton -Text 'Browse...' -Small
    $spriteProjectBrowse.Tag = 'SpriteProject'
    Add-UiFormField -Table $sprite -LabelText 'Sprite project folder' -Control $spriteProjectBox -Button $spriteProjectBrowse
    [void](Add-UiHint -Table $sprite -Text 'The five skills go to <folder>\.agents\skills, which DSH and other agent setups read; the folder is kept by Uninstall. Leave the option off to skip the download entirely.' -Height 44)

    $flow.Controls.Add($dest)
    $flow.Controls.Add($repo)
    $flow.Controls.Add($port)
    $flow.Controls.Add($safety)
    $flow.Controls.Add($sprite)
    $script:UiState.FormSections = @($dest, $repo, $port, $safety, $sprite)
    $script:UiState.Fields = @{
        InstallDir = $installBox
        AppHome = $appHomeBox
        AppData = $appDataBox
        Upstream = $upstreamBox
        Source = $sourceBox
        Imported = $importedBox
        Branch = $branchBox
        Port = $portNumeric
        SpriteProject = $spriteProjectBox
    }
    $script:UiState.BrowseButtons = @{
        InstallDir = $installBrowse
        AppHome = $appHomeBrowse
        AppData = $appDataBrowse
        Imported = $importedBrowse
        SpriteProject = $spriteProjectBrowse
    }
    $script:UiState.ConfigStateLabel = $configState
    $script:UiState.SourceSection = $repo
    $script:UiState.PortSection = $port
    $script:UiState.RemoveAppDataCheck = $removeData
    $script:UiState.SafetyNoteLabel = $safetyNote
    $script:UiState.SpriteSkillsSection = $sprite
    $script:UiState.SpriteSkillsCheck = $spriteCheck
    $script:UiState.ConfigFlow = $flow

    foreach ($key in @('InstallDir', 'AppHome', 'AppData', 'Imported', 'SpriteProject')) {
        $button = $script:UiState.BrowseButtons[$key]
        $button.Add_Click({ Browse-UiField -Field ([string]$this.Tag) })
    }
    $autoPort.Add_Click({ Auto-UiDetectPort })
    $spriteCheck.Add_CheckedChanged({ Update-SpriteSkillsUiState })
    $installBox.Add_Leave({ Update-UiInstallDefaults; if ($script:UiState.SelectedAction -ne 'Install') { Try-UiLoadInstance -Announce:$false | Out-Null } })
    $flow.Add_SizeChanged({ Update-UiSectionWidths })
    return $pageInfo
}

function New-ProgressPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 3 OF 5' -Title 'Install and build' -Subtitle 'The live log is copyable. A complete copy is also saved to the instance log folder.'
    $table = New-Object System.Windows.Forms.TableLayoutPanel
    $table.Dock = [System.Windows.Forms.DockStyle]::Fill
    $table.ColumnCount = 1
    $table.RowCount = 4
    $table.BackColor = $script:ColorCard
    $statusRow = New-Object System.Windows.Forms.RowStyle
    $statusRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $statusRow.Height = 118
    [void]$table.RowStyles.Add($statusRow)
    $logHeaderRow = New-Object System.Windows.Forms.RowStyle
    $logHeaderRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $logHeaderRow.Height = 38
    [void]$table.RowStyles.Add($logHeaderRow)
    $logRow = New-Object System.Windows.Forms.RowStyle
    $logRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $logRow.Height = 100
    [void]$table.RowStyles.Add($logRow)
    $noteRow = New-Object System.Windows.Forms.RowStyle
    $noteRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $noteRow.Height = 26
    [void]$table.RowStyles.Add($noteRow)

    $statusCard = New-Object System.Windows.Forms.Panel
    $statusCard.Dock = [System.Windows.Forms.DockStyle]::Fill
    $statusCard.BackColor = [Drawing.Color]::FromArgb(247, 251, 248)
    $statusCard.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 12)
    $statusCard.Add_Paint({
        param($sender, $eventArgs)
        $pen = New-Object Drawing.Pen($script:ColorBorder, 1)
        $eventArgs.Graphics.DrawRectangle($pen, 0, 0, $sender.Width - 1, $sender.Height - 1)
        $pen.Dispose()
    })
    $statusTable = New-Object System.Windows.Forms.TableLayoutPanel
    $statusTable.Dock = [System.Windows.Forms.DockStyle]::Fill
    $statusTable.ColumnCount = 2
    $statusTable.RowCount = 3
    $statusTable.BackColor = [Drawing.Color]::Transparent
    $statusTable.Padding = New-Object System.Windows.Forms.Padding(16, 12, 16, 10)
    $statusCol1 = New-Object System.Windows.Forms.ColumnStyle
    $statusCol1.SizeType = [System.Windows.Forms.SizeType]::Percent
    $statusCol1.Width = 100
    [void]$statusTable.ColumnStyles.Add($statusCol1)
    $statusCol2 = New-Object System.Windows.Forms.ColumnStyle
    $statusCol2.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $statusCol2.Width = 90
    [void]$statusTable.ColumnStyles.Add($statusCol2)
    foreach ($height in @(28, 30, 26)) {
        $rowStyle = New-Object System.Windows.Forms.RowStyle
        $rowStyle.SizeType = [System.Windows.Forms.SizeType]::Absolute
        $rowStyle.Height = $height
        [void]$statusTable.RowStyles.Add($rowStyle)
    }
    $stageLabel = New-UiLabel -Text 'Ready to start' -Size 12 -Bold -Color $script:ColorInk
    $stageLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $messageLabel = New-UiLabel -Text 'Choose your settings and start the setup.' -Size 9 -Color $script:ColorMuted
    $messageLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $percentLabel = New-UiLabel -Text '0%' -Size 9 -Bold -Color $script:ColorAccent -Align 'MiddleRight'
    $percentLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $elapsedLabel = New-UiLabel -Text '' -Size 8.5 -Color $script:ColorMuted -Align 'MiddleRight'
    $elapsedLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Minimum = 0
    $progress.Maximum = 100
    $progress.Value = 0
    $progress.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
    $progress.Dock = [System.Windows.Forms.DockStyle]::Fill
    $progress.Margin = New-Object System.Windows.Forms.Padding(0, 4, 0, 2)
    $statusTable.Controls.Add($stageLabel, 0, 0)
    $statusTable.Controls.Add($percentLabel, 1, 0)
    $statusTable.Controls.Add($messageLabel, 0, 1)
    $statusTable.Controls.Add($elapsedLabel, 1, 1)
    $statusTable.Controls.Add($progress, 0, 2)
    $statusTable.SetColumnSpan($progress, 2)
    $statusCard.Controls.Add($statusTable)

    $logHeader = New-Object System.Windows.Forms.Panel
    $logHeader.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logHeader.BackColor = $script:ColorCard
    $logHeaderLayout = New-Object System.Windows.Forms.TableLayoutPanel
    $logHeaderLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logHeaderLayout.ColumnCount = 2
    $logHeaderLayout.RowCount = 1
    $logHeaderLayout.BackColor = $script:ColorCard
    $logHeaderCol1 = New-Object System.Windows.Forms.ColumnStyle
    $logHeaderCol1.SizeType = [System.Windows.Forms.SizeType]::Percent
    $logHeaderCol1.Width = 100
    [void]$logHeaderLayout.ColumnStyles.Add($logHeaderCol1)
    $logHeaderCol2 = New-Object System.Windows.Forms.ColumnStyle
    $logHeaderCol2.SizeType = [System.Windows.Forms.SizeType]::AutoSize
    [void]$logHeaderLayout.ColumnStyles.Add($logHeaderCol2)
    $logTitle = New-UiLabel -Text 'INSTALLATION LOG' -Size 8.5 -Bold -Color $script:ColorMuted
    $logTitle.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logTitle.Padding = New-Object System.Windows.Forms.Padding(2, 0, 0, 0)
    $logActions = New-Object System.Windows.Forms.FlowLayoutPanel
    $logActions.AutoSize = $true
    $logActions.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $logActions.WrapContents = $false
    $logActions.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $logActions.BackColor = $script:ColorCard
    $copyLog = New-UiButton -Text 'Copy log' -Small
    $copyLog.Width = 98
    $copyLog.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $openLog = New-UiButton -Text 'Open file' -Small
    $openLog.Width = 94
    $openLog.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    [void]$logActions.Controls.Add($copyLog)
    [void]$logActions.Controls.Add($openLog)
    $logHeaderLayout.Controls.Add($logTitle, 0, 0)
    $logHeaderLayout.Controls.Add($logActions, 1, 0)
    $logHeader.Controls.Add($logHeaderLayout)

    $logBox = New-Object System.Windows.Forms.TextBox
    $logBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logBox.Multiline = $true
    $logBox.ReadOnly = $true
    $logBox.BackColor = [Drawing.Color]::FromArgb(14, 31, 24)
    $logBox.ForeColor = [Drawing.Color]::FromArgb(216, 235, 223)
    $logBox.Font = New-Object Drawing.Font('Consolas', [single]9, [Drawing.FontStyle]::Regular)
    $logBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $logBox.WordWrap = $false
    $logBox.HideSelection = $false
    $logBox.ScrollBars = [System.Windows.Forms.ScrollBars]::Both
    $logBox.MaxLength = 0
    $logBox.Margin = New-Object System.Windows.Forms.Padding(0)

    $note = New-Object System.Windows.Forms.Panel
    $note.Dock = [System.Windows.Forms.DockStyle]::Fill
    $note.BackColor = $script:ColorCard
    $noteLabel = New-UiLabel -Text 'Full log file: (created when setup starts)' -Size 8.5 -Color $script:ColorMuted
    $noteLabel.Location = New-Object Drawing.Point(2, 5)
    $noteLabel.Size = New-Object Drawing.Size(700, 18)
    $noteLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $note.Controls.Add($noteLabel)

    $table.Controls.Add($statusCard, 0, 0)
    $table.Controls.Add($logHeader, 0, 1)
    $table.Controls.Add($logBox, 0, 2)
    $table.Controls.Add($note, 0, 3)
    $pageInfo.Body.Controls.Add($table)

    $copyLog.Add_Click({ Copy-UiLog })
    $openLog.Add_Click({ Open-UiLog })
    $context = New-Object System.Windows.Forms.ContextMenuStrip
    $itemCopy = $context.Items.Add('Copy selected text')
    $itemCopy.Add_Click({
        if ($script:UiState.LogBox.SelectedText.Length -gt 0) {
            [System.Windows.Forms.Clipboard]::SetText($script:UiState.LogBox.SelectedText)
        }
    })
    $itemCopyAll = $context.Items.Add('Copy full log')
    $itemCopyAll.Add_Click({ Copy-UiLog })
    $itemOpen = $context.Items.Add('Open log file')
    $itemOpen.Add_Click({ Open-UiLog })
    $logBox.ContextMenuStrip = $context

    $script:UiState.StageLabel = $stageLabel
    $script:UiState.MessageLabel = $messageLabel
    $script:UiState.PercentLabel = $percentLabel
    $script:UiState.ElapsedLabel = $elapsedLabel
    $script:UiState.ProgressBar = $progress
    $script:UiState.LogBox = $logBox
    $script:UiState.LogPathLabel = $noteLabel
    $script:UiState.CopyLogButton = $copyLog
    $script:UiState.OpenLogButton = $openLog
    $script:UiState.ProgressPageInfo = $pageInfo
    return $pageInfo
}

function Add-ReportRow {
    param(
        [System.Windows.Forms.TableLayoutPanel]$Table,
        [string]$Label,
        [string]$Value = '',
        [double]$Height = 36
    )
    Add-UiRowStyle -Table $Table -Height $Height
    $row = $Table.RowCount - 1
    $name = New-UiLabel -Text $Label -Size 8.75 -Bold -Color $script:ColorMuted
    $name.Dock = [System.Windows.Forms.DockStyle]::Fill
    $name.Margin = New-Object System.Windows.Forms.Padding(0, 5, 12, 5)
    $val = New-UiLabel -Text $Value -Size 9.25 -Color $script:ColorInk
    $val.Dock = [System.Windows.Forms.DockStyle]::Fill
    $val.Margin = New-Object System.Windows.Forms.Padding(0, 5, 0, 5)
    $val.AutoEllipsis = $true
    Add-UiControl -Table $Table -Control $name -Row $row -Column 0
    Add-UiControl -Table $Table -Control $val -Row $row -Column 1
    return $val
}

function New-ReportPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 4 OF 5' -Title 'Setup report' -Subtitle 'Review what changed, where the log is, and how to recover if setup failed.'
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 2
    $layout.BackColor = $script:ColorCard
    $reportRow = New-Object System.Windows.Forms.RowStyle
    $reportRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $reportRow.Height = 100
    [void]$layout.RowStyles.Add($reportRow)
    $buttonRow = New-Object System.Windows.Forms.RowStyle
    $buttonRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $buttonRow.Height = 52
    [void]$layout.RowStyles.Add($buttonRow)

    $scroll = New-Object System.Windows.Forms.Panel
    $scroll.Dock = [System.Windows.Forms.DockStyle]::Fill
    $scroll.AutoScroll = $true
    $scroll.BackColor = $script:ColorCard

    $reportTable = New-Object System.Windows.Forms.TableLayoutPanel
    $reportTable.Dock = [System.Windows.Forms.DockStyle]::Top
    $reportTable.AutoSize = $true
    $reportTable.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $reportTable.ColumnCount = 2
    $reportTable.RowCount = 0
    $reportTable.BackColor = $script:ColorCard
    $reportTable.Padding = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    $col1 = New-Object System.Windows.Forms.ColumnStyle
    $col1.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $col1.Width = 150
    [void]$reportTable.ColumnStyles.Add($col1)
    $col2 = New-Object System.Windows.Forms.ColumnStyle
    $col2.SizeType = [System.Windows.Forms.SizeType]::Percent
    $col2.Width = 100
    [void]$reportTable.ColumnStyles.Add($col2)

    Add-UiRowStyle -Table $reportTable -Height 60
    $banner = New-Object System.Windows.Forms.Panel
    $banner.Dock = [System.Windows.Forms.DockStyle]::Fill
    $banner.BackColor = $script:ColorSoftGreen
    $banner.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 12)
    $bannerLabel = New-UiLabel -Text 'Setup result' -Size 10.5 -Bold -Color $script:ColorSuccess
    $bannerLabel.Location = New-Object Drawing.Point(14, 8)
    $bannerLabel.Size = New-Object Drawing.Size(700, 44)
    $bannerLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $bannerLabel.AutoEllipsis = $true
    $banner.Controls.Add($bannerLabel)
    Add-UiControl -Table $reportTable -Control $banner -Row 0 -Column 0 -ColumnSpan 2

    $reportValues = @{}
    $reportValues.Action = Add-ReportRow -Table $reportTable -Label 'Action'
    $reportValues.InstallDir = Add-ReportRow -Table $reportTable -Label 'Install directory'
    $reportValues.AppHome = Add-ReportRow -Table $reportTable -Label 'App Home (kept)'
    $reportValues.AppData = Add-ReportRow -Table $reportTable -Label 'AppData'
    $reportValues.Port = Add-ReportRow -Table $reportTable -Label 'Debug port'
    $reportValues.Editor = Add-ReportRow -Table $reportTable -Label 'Editor binary'
    $reportValues.Sprite = Add-ReportRow -Table $reportTable -Label 'Sprite skills'
    $reportValues.Log = Add-ReportRow -Table $reportTable -Label 'Log file'
    $reportValues.Notes = Add-ReportRow -Table $reportTable -Label 'Notes' -Height 58
    $scroll.Controls.Add($reportTable)

    $buttons = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.Dock = [System.Windows.Forms.DockStyle]::Fill
    $buttons.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $buttons.WrapContents = $false
    $buttons.BackColor = $script:ColorCard
    $buttons.Padding = New-Object System.Windows.Forms.Padding(0, 8, 0, 0)
    $openHome = New-UiButton -Text 'Open App Home' -Small
    $openInstall = New-UiButton -Text 'Open install folder' -Small
    $openLog = New-UiButton -Text 'Open log file' -Small
    $copyLog = New-UiButton -Text 'Copy log' -Small
    foreach ($btn in @($openHome, $openInstall, $openLog, $copyLog)) {
        $btn.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
        $btn.Width = 126
        [void]$buttons.Controls.Add($btn)
    }
    $copyLog.Add_Click({ Copy-UiLog })
    $openLog.Add_Click({ Open-UiLog })
    $openInstall.Add_Click({ Open-UiFolder -Which Install })
    $openHome.Add_Click({ Open-UiFolder -Which AppHome })

    $layout.Controls.Add($scroll, 0, 0)
    $layout.Controls.Add($buttons, 0, 1)
    $pageInfo.Body.Controls.Add($layout)

    $script:UiState.ReportBanner = $bannerLabel
    $script:UiState.ReportValues = $reportValues
    $script:UiState.ReportButtons = $buttons
    $script:UiState.ReportOpenInstall = $openInstall
    $script:UiState.ReportOpenHome = $openHome
    return $pageInfo
}

function New-FinishPage {
    $pageInfo = New-WizardPage -Eyebrow 'STEP 5 OF 5' -Title 'Run or exit' -Subtitle 'Launch the editor when you are ready. You can close this wizard without losing the instance.'
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $layout.ColumnCount = 1
    $layout.RowCount = 7
    $layout.BackColor = $script:ColorCard
    $spacer1 = New-Object System.Windows.Forms.RowStyle
    $spacer1.SizeType = [System.Windows.Forms.SizeType]::Percent
    $spacer1.Height = 50
    [void]$layout.RowStyles.Add($spacer1)
    foreach ($spec in @(66, 42, 44, 74, 64)) {
        $style = New-Object System.Windows.Forms.RowStyle
        $style.SizeType = [System.Windows.Forms.SizeType]::Absolute
        $style.Height = $spec
        [void]$layout.RowStyles.Add($style)
    }
    $spacer2 = New-Object System.Windows.Forms.RowStyle
    $spacer2.SizeType = [System.Windows.Forms.SizeType]::Percent
    $spacer2.Height = 50
    [void]$layout.RowStyles.Add($spacer2)

    $badge = New-UiLabel -Text 'READY' -Size 34 -Bold -Color $script:ColorSuccess -Align 'MiddleCenter'
    $badge.Dock = [System.Windows.Forms.DockStyle]::Fill
    $badge.Margin = New-Object System.Windows.Forms.Padding(0)
    $title = New-UiLabel -Text 'Your isolated build is ready.' -Size 18 -Bold -Color $script:ColorInk -Align 'MiddleCenter'
    $title.Dock = [System.Windows.Forms.DockStyle]::Fill
    $message = New-UiLabel -Text '' -Size 9.5 -Color $script:ColorMuted -Align 'MiddleCenter'
    $message.Dock = [System.Windows.Forms.DockStyle]::Fill
    $details = New-UiLabel -Text '' -Size 9 -Color $script:ColorMuted -Align 'MiddleCenter'
    $details.Dock = [System.Windows.Forms.DockStyle]::Fill
    $details.Padding = New-Object System.Windows.Forms.Padding(20, 0, 20, 0)

    $buttonPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttonPanel.AutoSize = $true
    $buttonPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $buttonPanel.WrapContents = $false
    $buttonPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $buttonPanel.BackColor = $script:ColorCard
    $buttonPanel.Anchor = [System.Windows.Forms.AnchorStyles]::None
    $runButton = New-UiButton -Text 'Run' -Primary
    $runButton.Width = 190
    $runButton.Height = 48
    $runButton.Margin = New-Object System.Windows.Forms.Padding(0, 0, 12, 0)
    $exitButton = New-UiButton -Text 'Exit'
    $exitButton.Width = 150
    $exitButton.Height = 48
    $exitButton.Margin = New-Object System.Windows.Forms.Padding(0)
    [void]$buttonPanel.Controls.Add($runButton)
    [void]$buttonPanel.Controls.Add($exitButton)

    $layout.Controls.Add($badge, 0, 1)
    $layout.Controls.Add($title, 0, 2)
    $layout.Controls.Add($message, 0, 3)
    $layout.Controls.Add($details, 0, 4)
    $layout.Controls.Add($buttonPanel, 0, 5)
    $pageInfo.Body.Controls.Add($layout)

    $runButton.Add_Click({ Run-UiInstance })
    $exitButton.Add_Click({ Close-UiForm })
    $script:UiState.FinishBadge = $badge
    $script:UiState.FinishTitle = $title
    $script:UiState.FinishMessage = $message
    $script:UiState.FinishDetails = $details
    $script:UiState.FinishRun = $runButton
    $script:UiState.FinishExit = $exitButton
    return $pageInfo
}

function Update-UiSectionWidths {
    $flow = $script:UiState.ConfigFlow
    if ($null -eq $flow) { return }
    $width = [Math]::Max(520, $flow.ClientSize.Width - 26)
    foreach ($section in @($script:UiState.FormSections)) {
        if ($null -ne $section) {
            $section.MinimumSize = New-Object Drawing.Size($width, 0)
            $section.MaximumSize = New-Object Drawing.Size($width, 0)
            $section.Width = $width
        }
    }
}

function Set-UiAction {
    param([string]$Action)

    if ($script:UiState.UpdatingAction) { return }
    if ($Action -notin @('Install', 'Repair', 'Uninstall')) { return }
    $script:UiState.UpdatingAction = $true
    try {
        $script:UiState.SelectedAction = $Action
        foreach ($key in $script:UiState.ActionRadios.Keys) {
            $script:UiState.ActionRadios[$key].Checked = ($key -eq $Action)
            $script:UiState.ActionCards[$key].Invalidate()
        }
        Update-UiActionMode
        Update-UiFooter
    }
    finally {
        $script:UiState.UpdatingAction = $false
    }
}

function Update-SpriteSkillsUiState {
    $state = $script:UiState
    if ($null -eq $state -or $null -eq $state.SpriteSkillsCheck) { return }
    if ($null -eq $state.Fields -or -not $state.Fields.ContainsKey('SpriteProject')) { return }
    $enabled = [bool]$state.SpriteSkillsCheck.Checked
    $box = $state.Fields['SpriteProject']
    $box.ReadOnly = -not $enabled
    $box.BackColor = if ($enabled) { [Drawing.Color]::White } else { $script:ColorFieldLocked }
    if ($state.BrowseButtons.ContainsKey('SpriteProject')) {
        $state.BrowseButtons['SpriteProject'].Enabled = $enabled
    }
}

function Update-UiActionMode {
    if ($null -eq $script:UiState.Fields -or $script:UiState.Fields.Count -eq 0) { return }
    $action = $script:UiState.SelectedAction
    $fields = $script:UiState.Fields
    $browse = $script:UiState.BrowseButtons

    $fields.InstallDir.ReadOnly = $false
    $fields.InstallDir.BackColor = [Drawing.Color]::White
    $browse.InstallDir.Enabled = $true

    $modify = ($action -ne 'Install')
    foreach ($key in @('AppHome', 'AppData')) {
        $fields[$key].ReadOnly = $modify
        $fields[$key].BackColor = if ($modify) { $script:ColorFieldLocked } else { [Drawing.Color]::White }
        $browse[$key].Enabled = -not $modify
    }

    $script:UiState.SourceSection.Visible = ($action -eq 'Install')
    $script:UiState.PortSection.Visible = ($action -ne 'Uninstall')
    $script:UiState.RemoveAppDataCheck.Visible = ($action -eq 'Uninstall')
    if ($null -ne $script:UiState.SpriteSkillsSection) {
        $script:UiState.SpriteSkillsSection.Visible = ($action -ne 'Uninstall')
        if ($action -ne 'Uninstall') { Update-SpriteSkillsUiState }
    }
    $fields['Port'].Enabled = ($action -ne 'Uninstall')

    if ($script:UiState.ProgressPageInfo) {
        switch ($action) {
            'Install' {
                $script:UiState.StepTitles[2].Text = 'Install and build'
                $script:UiState.StepSubtitles[2].Text = 'Clone, toolchain, compile'
                $script:UiState.ProgressPageInfo.TitleLabel.Text = 'Install and build'
                $script:UiState.ProgressPageInfo.SubtitleLabel.Text = 'The live log is copyable. A complete copy is also saved to the instance log folder.'
            }
            'Repair' {
                $script:UiState.StepTitles[2].Text = 'Repair and rebuild'
                $script:UiState.StepSubtitles[2].Text = 'Reinstall and compile'
                $script:UiState.ProgressPageInfo.TitleLabel.Text = 'Repair and rebuild'
                $script:UiState.ProgressPageInfo.SubtitleLabel.Text = 'App Home assets are preserved while the source and portable toolchain are replaced.'
            }
            'Uninstall' {
                $script:UiState.StepTitles[2].Text = 'Remove and clean'
                $script:UiState.StepSubtitles[2].Text = 'Delete managed files'
                $script:UiState.ProgressPageInfo.TitleLabel.Text = 'Remove and clean'
                $script:UiState.ProgressPageInfo.SubtitleLabel.Text = 'The checkout, dependencies, and launchers are removed. App Home projects are preserved.'
            }
        }
        Update-UiStepIndicators
    }

    switch ($action) {
        'Install' {
            $script:UiState.SafetyNoteLabel.Text = 'Dependencies are downloaded into the install directory only. No global packages, PATH entries, services, or shortcuts are created. App Home projects are separate from the build.'
            $script:UiState.ConfigStateLabel.Text = 'New instance. All paths must be empty or dedicated to this instance.'
            $script:UiState.ConfigStateLabel.ForeColor = $script:ColorMuted
        }
        'Repair' {
            $script:UiState.SafetyNoteLabel.Text = 'Repair removes the managed checkout and portable toolchain, then downloads and rebuilds them. Recovery launchers and the App Home are left untouched.'
            if ($null -ne $script:UiState.LoadedConfig) {
                $script:UiState.ConfigStateLabel.Text = "Loaded saved instance: $([string](Get-Prop $script:UiState.LoadedConfig 'instanceName' ''))"
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorSuccess
            }
            else {
                $script:UiState.ConfigStateLabel.Text = 'Choose the existing install folder. Its instance.json will be loaded.'
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorWarning
            }
        }
        'Uninstall' {
            $script:UiState.SafetyNoteLabel.Text = 'Uninstall removes only installer-managed content and optionally this instance''s AppData. The App Home and its projects/assets are always kept. Unknown files left in the install folder are preserved.'
            if ($null -ne $script:UiState.LoadedConfig) {
                $script:UiState.ConfigStateLabel.Text = "Loaded saved instance: $([string](Get-Prop $script:UiState.LoadedConfig 'instanceName' ''))"
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorSuccess
            }
            else {
                $script:UiState.ConfigStateLabel.Text = 'Choose the existing install folder. Its instance.json will be loaded.'
                $script:UiState.ConfigStateLabel.ForeColor = $script:ColorWarning
            }
        }
    }
}

function Set-UiDefaults {
    param([object]$Config)

    $fields = $script:UiState.Fields
    $fields.InstallDir.Text = [string](Get-Prop $Config 'installDir' '')
    $fields.AppHome.Text = [string](Get-Prop $Config 'appHome' '')
    $fields.AppData.Text = [string](Get-Prop $Config 'appData' '')
    $fields.Upstream.Text = [string](Get-Prop $Config 'upstreamUrl' '')
    $fields.Source.Text = [string](Get-Prop $Config 'sourceUrl' '')
    $fields.Imported.Text = [string](Get-Prop $Config 'importedSource' '')
    $fields.Branch.Text = [string](Get-Prop $Config 'branch' '')
    try {
        $fields.Port.Value = [Math]::Max($fields.Port.Minimum, [Math]::Min($fields.Port.Maximum, [decimal](Get-Prop $Config 'port' 7007)))
    }
    catch { }
    if ($null -ne $script:UiState.SpriteSkillsCheck) {
        $script:UiState.SpriteSkillsCheck.Checked = [bool](Get-Prop $Config 'spriteSkills' $false)
        if ($fields.ContainsKey('SpriteProject')) {
            $fields['SpriteProject'].Text = [string](Get-Prop $Config 'spriteProject' '')
        }
        Update-SpriteSkillsUiState
    }
    $script:UiState.InstallDefaults = [pscustomobject]@{
        InstallDir = [string](Get-Prop $Config 'installDir' '')
        AppHome = [string](Get-Prop $Config 'appHome' '')
        AppData = [string](Get-Prop $Config 'appData' '')
    }
    $script:UiState.LoadedConfig = $null
}

function Update-UiInstallDefaults {
    if ($script:UiState.SelectedAction -ne 'Install') { return }
    $fields = $script:UiState.Fields
    $previous = $script:UiState.InstallDefaults
    if ($null -eq $previous) { return }
    $newInstall = Get-CanonicalPath $fields.InstallDir.Text
    if ([string]::IsNullOrEmpty($newInstall)) { return }
    $oldName = Get-InstanceNameFromPath $previous.InstallDir
    $newName = Get-InstanceNameFromPath $newInstall

    $appHomeText = Get-CanonicalPath $fields.AppHome.Text
    if ([string]::IsNullOrEmpty($appHomeText) -or (Test-SamePath $appHomeText $previous.AppHome)) {
        $fields.AppHome.Text = Join-Path $env:USERPROFILE $newName
    }
    $appDataText = Get-CanonicalPath $fields.AppData.Text
    if ([string]::IsNullOrEmpty($appDataText) -or (Test-SamePath $appDataText $previous.AppData)) {
        $fields.AppData.Text = Join-Path (Join-Path $env:LOCALAPPDATA 'Godot') $newName
    }
    $script:UiState.InstallDefaults = [pscustomobject]@{
        InstallDir = $newInstall
        AppHome = Get-CanonicalPath $fields.AppHome.Text
        AppData = Get-CanonicalPath $fields.AppData.Text
    }

    # Keep the sprite project under the App Home unless it was pointed somewhere else.
    $appHomeNow = Get-CanonicalPath $fields.AppHome.Text
    if ($appHomeNow -and $fields.ContainsKey('SpriteProject')) {
        $oldDefault = if ($previous.AppHome) { Join-Path $previous.AppHome $script:SpriteSkillsProjectName } else { '' }
        $spriteText = Get-CanonicalPath $fields.SpriteProject.Text
        if ([string]::IsNullOrEmpty($spriteText) -or ($oldDefault -and (Test-SamePath $spriteText $oldDefault))) {
            $fields.SpriteProject.Text = Join-Path $appHomeNow $script:SpriteSkillsProjectName
        }
    }
}

function Set-UiProgress {
    param(
        [int]$Percent,
        [string]$Stage,
        [string]$Message = ''
    )
    $state = $script:UiState
    if ($null -ne $state.ProgressBar) {
        $state.ProgressBar.Value = [Math]::Max(0, [Math]::Min(100, $Percent))
    }
    if ($Stage) { $state.StageLabel.Text = $Stage }
    if ($Message) { $state.MessageLabel.Text = $Message }
    $state.PercentLabel.Text = "$([Math]::Max(0, [Math]::Min(100, $Percent)))%"
}

function Set-UiStageColor {
    param([Drawing.Color]$Color)
    $script:UiState.StageLabel.ForeColor = $Color
}

function Update-UiStepIndicators {
    $current = $script:UiState.CurrentPage
    for ($i = 0; $i -lt 5; $i++) {
        $active = ($i -eq $current)
        $completed = ($i -lt $current)
        $number = $script:UiState.StepNumbers[$i]
        $title = $script:UiState.StepTitles[$i]
        $sub = $script:UiState.StepSubtitles[$i]
        if ($active) {
            $number.BackColor = $script:ColorAccent
            $number.ForeColor = [Drawing.Color]::White
            $title.ForeColor = [Drawing.Color]::White
            $sub.ForeColor = $script:ColorSidebarMuted
        }
        elseif ($completed) {
            $number.BackColor = [Drawing.Color]::FromArgb(30, 79, 56)
            $number.ForeColor = [Drawing.Color]::FromArgb(186, 219, 200)
            $title.ForeColor = [Drawing.Color]::FromArgb(214, 233, 221)
            $sub.ForeColor = [Drawing.Color]::FromArgb(120, 155, 136)
        }
        else {
            $number.BackColor = [Drawing.Color]::FromArgb(25, 61, 45)
            $number.ForeColor = $script:ColorSidebarMuted
            $title.ForeColor = $script:ColorSidebarMuted
            $sub.ForeColor = [Drawing.Color]::FromArgb(104, 138, 120)
        }
        if ($number.Controls.Count -gt 0) {
            $number.Controls[0].ForeColor = $number.ForeColor
        }
    }
}

function Set-UiPage {
    param([int]$Index)

    if ($Index -lt 0 -or $Index -ge $script:UiState.Pages.Count) { return }
    $script:UiState.CurrentPage = $Index
    for ($i = 0; $i -lt $script:UiState.Pages.Count; $i++) {
        $script:UiState.Pages[$i].Visible = ($i -eq $Index)
    }
    if ($Index -eq 1) {
        Update-UiActionMode
        Update-UiSectionWidths
    }
    if ($Index -eq 3) { Populate-UiReport }
    if ($Index -eq 4) { Populate-UiFinish }
    Update-UiStepIndicators
    Update-UiFooter
}

function Update-UiFooter {
    $state = $script:UiState
    $page = $state.CurrentPage
    $back = $state.BtnBack
    $next = $state.BtnNext
    $cancel = $state.BtnCancel
    $hint = $state.FooterHint
    foreach ($button in @($back, $next, $cancel)) {
        $button.Visible = $true
        $button.Enabled = $true
    }
    $hint.Text = ''

    if ($page -eq 0) {
        $back.Visible = $false
        $next.Visible = $true
        $next.Text = 'Continue'
        $cancel.Text = 'Cancel'
        $hint.Text = 'Everything is installed only in the paths you choose.'
    }
    elseif ($page -eq 1) {
        $back.Visible = $true
        $next.Visible = $true
        $cancel.Visible = $true
        $cancel.Text = 'Cancel'
        switch ($state.SelectedAction) {
            'Install' { $next.Text = 'Install now' }
            'Repair' { $next.Text = 'Repair now' }
            'Uninstall' { $next.Text = 'Uninstall now' }
        }
        $hint.Text = 'A fresh build commonly takes 30-90 minutes. Logs stream on the next page.'
    }
    elseif ($page -eq 2) {
        if ($state.WorkerBusy) {
            $next.Visible = $false
            $back.Visible = $false
            $cancel.Visible = $true
            $cancel.Text = 'Cancel setup'
            $hint.Text = 'Setup is running. The live log is copyable and saved to disk.'
        }
        elseif ($state.WorkerCompleted) {
            $back.Visible = -not $state.WorkerSuccess
            $back.Text = 'Settings'
            $next.Visible = $true
            $next.Text = if ($state.WorkerSuccess) { 'Continue' } else { 'View report' }
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
            $hint.Text = if ($state.WorkerSuccess) { 'Setup completed successfully.' } else { 'Setup did not complete. The log is retained for troubleshooting.' }
        }
        else {
            $next.Visible = $false
            $back.Visible = $false
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
        }
    }
    elseif ($page -eq 3) {
        if ($state.WorkerSuccess) {
            $back.Visible = $false
            $next.Visible = $true
            $next.Text = 'Finish'
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
            $hint.Text = 'The report can be revisited from the log file.'
        }
        else {
            $back.Visible = $true
            $back.Text = 'Settings'
            $next.Visible = $false
            $cancel.Visible = $true
            $cancel.Text = 'Exit'
            $hint.Text = 'Use Settings to retry with a different path or source.'
        }
    }
    else {
        foreach ($button in @($back, $next, $cancel)) { $button.Visible = $false }
    }
}

function New-InstallerUi {
    Initialize-UiTheme
    $state = $script:UiState
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Godot Forge - Source Installer'
    $workingArea = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $clientWidth = [Math]::Max(980, [Math]::Min(1140, $workingArea.Width - 40))
    $clientHeight = [Math]::Max(640, [Math]::Min(820, $workingArea.Height - 60))
    $form.ClientSize = New-Object Drawing.Size($clientWidth, $clientHeight)
    $form.MinimumSize = New-Object Drawing.Size([Math]::Min(1000, $clientWidth + 16), [Math]::Min(700, $clientHeight + 39))
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.BackColor = $script:ColorBg
    $form.Font = New-UiFont -Size 9.75
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
    $form.MaximizeBox = $true
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::Sizable
    $form.Icon = [System.Drawing.SystemIcons]::Application
    $state.Form = $form

    $root = New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock = [System.Windows.Forms.DockStyle]::Fill
    $root.ColumnCount = 1
    $root.RowCount = 3
    $root.BackColor = $script:ColorBg
    $headerRow = New-Object System.Windows.Forms.RowStyle
    $headerRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $headerRow.Height = 88
    [void]$root.RowStyles.Add($headerRow)
    $middleRow = New-Object System.Windows.Forms.RowStyle
    $middleRow.SizeType = [System.Windows.Forms.SizeType]::Percent
    $middleRow.Height = 100
    [void]$root.RowStyles.Add($middleRow)
    $footerRow = New-Object System.Windows.Forms.RowStyle
    $footerRow.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $footerRow.Height = 76
    [void]$root.RowStyles.Add($footerRow)

    $header = New-Object System.Windows.Forms.TableLayoutPanel
    $header.Dock = [System.Windows.Forms.DockStyle]::Fill
    $header.ColumnCount = 2
    $header.RowCount = 1
    $header.BackColor = [Drawing.Color]::White
    $headerAccentCol = New-Object System.Windows.Forms.ColumnStyle
    $headerAccentCol.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $headerAccentCol.Width = 6
    [void]$header.ColumnStyles.Add($headerAccentCol)
    $headerFillCol = New-Object System.Windows.Forms.ColumnStyle
    $headerFillCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $headerFillCol.Width = 100
    [void]$header.ColumnStyles.Add($headerFillCol)
    $accent = New-Object System.Windows.Forms.Panel
    $accent.Dock = [System.Windows.Forms.DockStyle]::Fill
    $accent.BackColor = $script:ColorAccent
    $headerContent = New-Object System.Windows.Forms.TableLayoutPanel
    $headerContent.Dock = [System.Windows.Forms.DockStyle]::Fill
    $headerContent.ColumnCount = 2
    $headerContent.RowCount = 1
    $headerContent.BackColor = [Drawing.Color]::White
    $headerTextCol = New-Object System.Windows.Forms.ColumnStyle
    $headerTextCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $headerTextCol.Width = 100
    [void]$headerContent.ColumnStyles.Add($headerTextCol)
    $headerVersionCol = New-Object System.Windows.Forms.ColumnStyle
    $headerVersionCol.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $headerVersionCol.Width = 180
    [void]$headerContent.ColumnStyles.Add($headerVersionCol)
    $headerText = New-Object System.Windows.Forms.Panel
    $headerText.Dock = [System.Windows.Forms.DockStyle]::Fill
    $headerText.Padding = New-Object System.Windows.Forms.Padding(22, 10, 0, 6)
    $title = New-UiLabel -Text 'Godot Forge' -Size 20 -Bold -Color $script:ColorInk
    $title.Dock = [System.Windows.Forms.DockStyle]::Top
    $title.Height = 38
    $subtitle = New-UiLabel -Text 'Isolated source installer for Godot forks' -Size 9.25 -Color $script:ColorMuted
    $subtitle.Dock = [System.Windows.Forms.DockStyle]::Top
    $subtitle.Height = 24
    $headerText.Controls.Add($subtitle)
    $headerText.Controls.Add($title)
    $version = New-UiLabel -Text ("v{0}  |  Windows" -f $script:InstallerVersion) -Size 8.5 -Color $script:ColorMuted -Align 'MiddleRight'
    $version.Dock = [System.Windows.Forms.DockStyle]::Fill
    $version.Padding = New-Object System.Windows.Forms.Padding(0, 0, 26, 0)
    $headerContent.Controls.Add($headerText, 0, 0)
    $headerContent.Controls.Add($version, 1, 0)
    $header.Controls.Add($accent, 0, 0)
    $header.Controls.Add($headerContent, 1, 0)

    $middle = New-Object System.Windows.Forms.TableLayoutPanel
    $middle.Dock = [System.Windows.Forms.DockStyle]::Fill
    $middle.ColumnCount = 2
    $middle.RowCount = 1
    $middle.BackColor = $script:ColorBg
    $sideCol = New-Object System.Windows.Forms.ColumnStyle
    $sideCol.SizeType = [System.Windows.Forms.SizeType]::Absolute
    $sideCol.Width = 252
    [void]$middle.ColumnStyles.Add($sideCol)
    $contentCol = New-Object System.Windows.Forms.ColumnStyle
    $contentCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $contentCol.Width = 100
    [void]$middle.ColumnStyles.Add($contentCol)

    $sidebar = New-Object System.Windows.Forms.Panel
    $sidebar.Dock = [System.Windows.Forms.DockStyle]::Fill
    $sidebar.BackColor = $script:ColorSidebar
    $sidebar.Padding = New-Object System.Windows.Forms.Padding(24, 24, 18, 20)
    $wizardLabel = New-UiLabel -Text 'SETUP WIZARD' -Size 8.25 -Bold -Color $script:ColorSidebarMuted
    $wizardLabel.Location = New-Object Drawing.Point(24, 24)
    $wizardLabel.Size = New-Object Drawing.Size(200, 18)
    $sidebar.Controls.Add($wizardLabel)
    $steps = @(
        @{ Title = 'Action'; Sub = 'Install, repair, or remove' },
        @{ Title = 'Configuration'; Sub = 'Paths, sources, and port' },
        @{ Title = 'Install and build'; Sub = 'Clone, toolchain, compile' },
        @{ Title = 'Report'; Sub = 'Summary and logs' },
        @{ Title = 'Finish'; Sub = 'Run or exit' }
    )
    for ($i = 0; $i -lt $steps.Count; $i++) {
        $top = 62 + ($i * 86)
        $numberPanel = New-Object System.Windows.Forms.Panel
        $numberPanel.Size = New-Object Drawing.Size(28, 28)
        $numberPanel.Location = New-Object Drawing.Point(24, $top)
        $numberPanel.BackColor = [Drawing.Color]::FromArgb(25, 61, 45)
        $numberLabel = New-UiLabel -Text ([string]($i + 1)) -Size 9.25 -Bold -Color $script:ColorSidebarMuted -Align 'MiddleCenter'
        $numberLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $numberPanel.Controls.Add($numberLabel)
        $stepTitle = New-UiLabel -Text $steps[$i].Title -Size 10.25 -Bold -Color $script:ColorSidebarMuted
        $stepTitle.Location = New-Object Drawing.Point(62, ($top - 2))
        $stepTitle.Size = New-Object Drawing.Size(170, 22)
        $stepSub = New-UiLabel -Text $steps[$i].Sub -Size 8.25 -Color ([Drawing.Color]::FromArgb(104, 138, 120))
        $stepSub.Location = New-Object Drawing.Point(62, ($top + 21))
        $stepSub.Size = New-Object Drawing.Size(170, 34)
        $sidebar.Controls.Add($numberPanel)
        $sidebar.Controls.Add($stepTitle)
        $sidebar.Controls.Add($stepSub)
        $state.StepNumbers += $numberPanel
        $state.StepTitles += $stepTitle
        $state.StepSubtitles += $stepSub
    }
    $sideFooter = New-UiLabel -Text "Local dependencies only.`r`nNo admin rights required.`r`nNo OneDrive writes." -Size 8.25 -Color $script:ColorSidebarMuted
    $sideFooter.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $sideFooter.Height = 76
    $sideFooter.Padding = New-Object System.Windows.Forms.Padding(0, 0, 0, 6)
    $sidebar.Controls.Add($sideFooter)

    $content = New-Object System.Windows.Forms.Panel
    $content.Dock = [System.Windows.Forms.DockStyle]::Fill
    $content.BackColor = $script:ColorBg
    $content.Padding = New-Object System.Windows.Forms.Padding(26, 20, 26, 12)
    $pageHost = New-Object System.Windows.Forms.Panel
    $pageHost.Dock = [System.Windows.Forms.DockStyle]::Fill
    $pageHost.BackColor = $script:ColorBg
    $content.Controls.Add($pageHost)
    $state.PageHost = $pageHost

    $middle.Controls.Add($sidebar, 0, 0)
    $middle.Controls.Add($content, 1, 0)

    $footer = New-Object System.Windows.Forms.Panel
    $footer.Dock = [System.Windows.Forms.DockStyle]::Fill
    $footer.BackColor = $script:ColorBg
    $footer.Padding = New-Object System.Windows.Forms.Padding(26, 9, 26, 14)
    $footerLayout = New-Object System.Windows.Forms.TableLayoutPanel
    $footerLayout.Dock = [System.Windows.Forms.DockStyle]::Fill
    $footerLayout.ColumnCount = 2
    $footerLayout.RowCount = 1
    $footerLayout.BackColor = $script:ColorBg
    $hintCol = New-Object System.Windows.Forms.ColumnStyle
    $hintCol.SizeType = [System.Windows.Forms.SizeType]::Percent
    $hintCol.Width = 100
    [void]$footerLayout.ColumnStyles.Add($hintCol)
    $buttonsCol = New-Object System.Windows.Forms.ColumnStyle
    $buttonsCol.SizeType = [System.Windows.Forms.SizeType]::AutoSize
    [void]$footerLayout.ColumnStyles.Add($buttonsCol)
    $hint = New-UiLabel -Text '' -Size 8.75 -Color $script:ColorMuted
    $hint.Dock = [System.Windows.Forms.DockStyle]::Fill
    $hint.Padding = New-Object System.Windows.Forms.Padding(0, 8, 12, 0)
    $footerButtons = New-Object System.Windows.Forms.FlowLayoutPanel
    $footerButtons.AutoSize = $true
    $footerButtons.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $footerButtons.WrapContents = $false
    $footerButtons.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $footerButtons.Anchor = [System.Windows.Forms.AnchorStyles]::Right
    $btnNext = New-UiButton -Text 'Continue' -Primary
    $btnNext.Width = 154
    $btnNext.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $btnCancel = New-UiButton -Text 'Cancel'
    $btnCancel.Width = 100
    $btnCancel.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $btnBack = New-UiButton -Text 'Back'
    $btnBack.Width = 90
    $btnBack.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    [void]$footerButtons.Controls.Add($btnNext)
    [void]$footerButtons.Controls.Add($btnCancel)
    [void]$footerButtons.Controls.Add($btnBack)
    $footerLayout.Controls.Add($hint, 0, 0)
    $footerLayout.Controls.Add($footerButtons, 1, 0)
    $footer.Controls.Add($footerLayout)

    $root.Controls.Add($header, 0, 0)
    $root.Controls.Add($middle, 0, 1)
    $root.Controls.Add($footer, 0, 2)
    $form.Controls.Add($root)

    $state.BtnNext = $btnNext
    $state.BtnCancel = $btnCancel
    $state.BtnBack = $btnBack
    $state.FooterHint = $hint

    $actionPage = New-ActionPage
    $configPage = New-ConfigPage
    $progressPage = New-ProgressPage
    $reportPage = New-ReportPage
    $finishPage = New-FinishPage
    foreach ($info in @($actionPage, $configPage, $progressPage, $reportPage, $finishPage)) {
        $state.Pages += $info.Page
        $pageHost.Controls.Add($info.Page)
    }

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 300
    $timer.Add_Tick({ Update-UiSetupTick })
    $state.Timer = $timer

    $btnNext.Add_Click({ Invoke-UiNext })
    $btnBack.Add_Click({ Invoke-UiBack })
    $btnCancel.Add_Click({ Invoke-UiCancel })
    $form.Add_FormClosing({ param($sender, $eventArgs) Invoke-UiFormClosing -EventArgs $eventArgs })
    $form.Add_FormClosed({ Close-UiRuntime })
    $form.Add_Shown({ try { $script:UiState.BtnNext.Focus() | Out-Null } catch { } })

    $defaults = New-DefaultConfiguration
    Set-UiDefaults -Config $defaults
    Set-UiAction -Action 'Install'
    Set-UiPage -Index 0
    return $form
}

function Apply-UiStartupContext {
    $action = [string]$env:GODOT_FORGE_ACTION
    $configPath = [string]$env:GODOT_FORGE_CONFIG
    if ($action -notin @('Repair', 'Uninstall', 'Install')) { return }
    if ([string]::IsNullOrWhiteSpace($configPath) -or -not (Test-Path -LiteralPath $configPath -PathType Leaf)) { return }

    $config = Read-JsonFile $configPath
    if ($null -eq $config) { return }
    $script:UiState.FromWrapper = $true
    $script:UiState.Fields.InstallDir.Text = [string](Get-Prop $config 'installDir' '')
    Set-UiAction -Action $action
    if ($action -ne 'Install') {
        $loaded = Try-UiLoadInstance -Announce:$false
        if (-not $loaded) { return }
    }
    else {
        Set-UiDefaults -Config $config
    }
    Set-UiPage -Index 1
}

function Try-UiLoadInstance {
    param([switch]$Announce)

    $state = $script:UiState
    $root = Get-CanonicalPath $state.Fields.InstallDir.Text
    if ([string]::IsNullOrEmpty($root)) {
        if ($Announce) { Show-UiError 'Choose the existing install folder first.' }
        return $false
    }
    $config = Read-InstanceConfiguration $root
    if ($null -eq $config) {
        $state.LoadedConfig = $null
        $state.ConfigStateLabel.Text = 'No managed instance was found at this path. Choose the folder containing instance.json.'
        $state.ConfigStateLabel.ForeColor = $script:ColorWarning
        if ($Announce) { Show-UiError "No managed Godot Forge instance was found in:`r`n$root`r`n`r`nChoose the folder containing instance.json." }
        return $false
    }

    $state.LoadedConfig = $config
    $state.Fields.InstallDir.Text = [string](Get-Prop $config 'installDir' $root)
    $state.Fields.AppHome.Text = [string](Get-Prop $config 'appHome' '')
    $state.Fields.AppData.Text = [string](Get-Prop $config 'appData' '')
    $state.Fields.Upstream.Text = [string](Get-Prop $config 'upstreamUrl' '')
    $state.Fields.Source.Text = [string](Get-Prop $config 'sourceUrl' '')
    $state.Fields.Imported.Text = [string](Get-Prop $config 'importedSource' '')
    $state.Fields.Branch.Text = [string](Get-Prop $config 'branch' '')
    try {
        $port = [int](Get-Prop $config 'port' 7007)
        $state.Fields.Port.Value = [Math]::Max([int]$state.Fields.Port.Minimum, [Math]::Min([int]$state.Fields.Port.Maximum, $port))
    }
    catch { }
    $state.ConfigStateLabel.Text = "Loaded instance '$([string](Get-Prop $config 'instanceName' ''))' from $root"
    $state.ConfigStateLabel.ForeColor = $script:ColorSuccess
    if ($null -ne $state.SpriteSkillsCheck) {
        $state.SpriteSkillsCheck.Checked = [bool](Get-Prop $config 'spriteSkills' $false)
        $state.Fields.SpriteProject.Text = [string](Get-Prop $config 'spriteProject' '')
        Update-SpriteSkillsUiState
    }
    return $true
}

function Build-UiConfiguration {
    param(
        [ValidateSet('Install', 'Repair', 'Uninstall')]
        [string]$Action
    )

    $state = $script:UiState
    $fields = $state.Fields
    $base = $state.LoadedConfig
    $install = Get-CanonicalPath $fields.InstallDir.Text
    if ($Action -eq 'Install' -or $null -eq $base) {
        $config = [ordered]@{
            managedBy = $script:AppName
            schema = $script:SchemaVersion
            action = $Action
            instanceName = Get-InstanceNameFromPath $install
            installDir = $install
            appHome = Get-CanonicalPath $fields.AppHome.Text
            appData = Get-CanonicalPath $fields.AppData.Text
            port = [int]$fields.Port.Value
            sourceUrl = $fields.Source.Text.Trim()
            upstreamUrl = $fields.Upstream.Text.Trim()
            importedSource = $fields.Imported.Text.Trim()
            branch = $fields.Branch.Text.Trim()
            spriteSkills = [bool]$state.SpriteSkillsCheck.Checked
            spriteProject = Get-CanonicalPath $fields.SpriteProject.Text
            installerSelf = [string]$env:GODOT_FORGE_SELF
            status = 'Planned'
            createdAt = Get-IsoNow
            updatedAt = Get-IsoNow
        }
        if ($Action -eq 'Install') {
            $config.removeAppData = $false
        }
        else {
            $config.installDir = [string](Get-Prop $base 'installDir' $install)
            $config.appHome = [string](Get-Prop $base 'appHome' '')
            $config.appData = [string](Get-Prop $base 'appData' '')
            $config.instanceName = [string](Get-Prop $base 'instanceName' (Get-InstanceNameFromPath $config.installDir))
            $config.sourceUrl = [string](Get-Prop $base 'sourceUrl' '')
            $config.upstreamUrl = [string](Get-Prop $base 'upstreamUrl' '')
            $config.importedSource = [string](Get-Prop $base 'importedSource' '')
            $config.branch = [string](Get-Prop $base 'branch' '')
            $config.createdAt = [string](Get-Prop $base 'createdAt' (Get-IsoNow))
        }
    }
    else {
        $config = [ordered]@{
            managedBy = $script:AppName
            schema = $script:SchemaVersion
            action = $Action
            instanceName = [string](Get-Prop $base 'instanceName' (Get-InstanceNameFromPath $install))
            installDir = [string](Get-Prop $base 'installDir' $install)
            appHome = [string](Get-Prop $base 'appHome' '')
            appData = [string](Get-Prop $base 'appData' '')
            port = [int]$fields.Port.Value
            sourceUrl = [string](Get-Prop $base 'sourceUrl' '')
            upstreamUrl = [string](Get-Prop $base 'upstreamUrl' '')
            importedSource = [string](Get-Prop $base 'importedSource' '')
            branch = [string](Get-Prop $base 'branch' '')
            spriteSkills = [bool]$state.SpriteSkillsCheck.Checked
            spriteProject = Get-CanonicalPath $fields.SpriteProject.Text
            installerSelf = [string]$env:GODOT_FORGE_SELF
            status = 'Planned'
            createdAt = [string](Get-Prop $base 'createdAt' (Get-IsoNow))
            updatedAt = Get-IsoNow
        }
    }
    $config.action = $Action
    if ($Action -eq 'Uninstall') {
        $config.removeAppData = [bool]$state.RemoveAppDataCheck.Checked
    }
    if ($Action -eq 'Repair') {
        $config.removeAppData = $false
    }
    if ([string]::IsNullOrEmpty([string]$config.installerSelf)) {
        $config.installerSelf = [string]$script:EngineScriptPath
    }
    return [pscustomobject]$config
}

function Show-UiWarningList {
    param(
        [string]$Title,
        [string[]]$Warnings
    )
    $text = ($Warnings -join "`r`n`r`n")
    return [System.Windows.Forms.MessageBox]::Show(
        $script:UiState.Form,
        $text,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    )
}

function Start-UiAction {
    $state = $script:UiState
    if ($state.WorkerBusy) { return }
    $action = $state.SelectedAction

    $base = $null
    if ($action -ne 'Install') {
        if ($null -eq $state.LoadedConfig -or -not (Test-SamePath ([string](Get-Prop $state.LoadedConfig 'installDir' '')) $state.Fields.InstallDir.Text)) {
            if (-not (Try-UiLoadInstance -Announce:$true)) { return }
        }
        $base = $state.LoadedConfig
        if ($null -eq $base) { return }
    }

    $config = Build-UiConfiguration -Action $action
    if ($action -ne 'Install' -and $null -ne $base) {
        $config.installDir = [string](Get-Prop $base 'installDir' $config.installDir)
        $config.appHome = [string](Get-Prop $base 'appHome' $config.appHome)
        $config.appData = [string](Get-Prop $base 'appData' $config.appData)
    }

    $validation = Test-InstallerConfiguration -Config $config -Action $action
    if ($validation.Errors.Count -gt 0) {
        Show-UiError ("Please fix the following before continuing:`r`n`r`n" + (($validation.Errors | ForEach-Object { "- $_" }) -join "`r`n"))
        return
    }
    if ($validation.Warnings.Count -gt 0) {
        $answer = Show-UiWarningList -Title 'Continue with warnings?' -Warnings $validation.Warnings
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }

    if ($action -eq 'Uninstall') {
        $text = "Remove this Godot Forge instance?`r`n`r`nInstall directory:`r`n$($config.installDir)`r`n`r`nApp Home (KEPT):`r`n$($config.appHome)`r`n`r`nAppData: $($config.appData)`r`nRemove AppData: $([bool]$config.removeAppData)`r`n`r`nThe checkout, portable toolchain, launchers, and instance metadata will be removed. App Home projects/assets are always kept."
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form, $text, 'Confirm uninstall',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }
    elseif ($action -eq 'Repair') {
        $text = "Repair this instance?`r`n`r`nThe managed checkout, portable toolchain, and generated launchers will be removed and downloaded again, then the editor will be rebuilt.`r`n`r`nApp Home (preserved):`r`n$($config.appHome)`r`n`r`nThis can take 30-90 minutes."
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form, $text, 'Confirm repair',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }

    Start-UiWorker -Config $config
}

function Start-UiWorker {
    param([object]$Config)

    $state = $script:UiState
    try {
        if ($state.JobDir -and (Test-Path -LiteralPath $state.JobDir -PathType Container)) {
            try { Remove-Item -LiteralPath $state.JobDir -Recurse -Force } catch { }
        }
        $jobRoot = Join-Path (Get-SafeTempDirectory) ('Job-' + [Guid]::NewGuid().ToString('N'))
        Ensure-Directory $jobRoot
        $state.JobDir = $jobRoot
        $state.ConfigPath = Join-Path $jobRoot 'config.json'
        $state.LogPath = Join-Path $jobRoot (([string]$Config.action).ToLowerInvariant() + '.log')
        $state.StatusPath = Join-Path $jobRoot 'status.json'
        $state.ResultPath = Join-Path $jobRoot 'result.json'
        $state.StdOutPath = Join-Path $jobRoot 'worker.stdout.log'
        $state.StdErrPath = Join-Path $jobRoot 'worker.stderr.log'
        Write-JsonFile -Path $state.ConfigPath -Object $Config

        $workerScript = Join-Path $jobRoot 'worker.ps1'
        if ([string]::IsNullOrWhiteSpace($script:EngineScriptPath) -or -not (Test-Path -LiteralPath $script:EngineScriptPath -PathType Leaf)) {
            throw 'The installer engine path is unavailable.'
        }
        Copy-Item -LiteralPath $script:EngineScriptPath -Destination $workerScript -Force

        $jobPath = Join-Path $jobRoot 'job.json'
        $job = [pscustomobject]@{
            action = [string]$Config.action
            configPath = $state.ConfigPath
            logPath = $state.LogPath
            statusPath = $state.StatusPath
            resultPath = $state.ResultPath
        }
        Write-JsonFile -Path $jobPath -Object $job
        Set-UiResetWorkerState
        $state.WorkerStartedAt = Get-Date
        $state.WorkerBusy = $true
        $state.WorkerCompleted = $false
        $state.WorkerSuccess = $false
        $state.WorkerCanceled = $false
        $state.WorkerResult = $null
        $state.WorkerStatus = $null
        $state.LogBox.Clear()
        Set-UiPage -Index 2
        Set-UiProgress -Percent 0 -Stage 'Starting setup' -Message 'Launching the isolated setup worker.'
        Set-UiStageColor -Color $script:ColorInk
        $state.LogPathLabel.Text = "Full log file: $($state.LogPath)"
        $state.PercentLabel.Text = '0%'
        $state.ElapsedLabel.Text = '0:00'

        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argString = '-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "' + $workerScript + '" -WorkerMode'
        $previousJob = $env:GODOT_FORGE_WORKER_JOB
        $env:GODOT_FORGE_WORKER_JOB = $jobPath
        try {
            $process = Start-Process -FilePath $psExe -ArgumentList $argString -PassThru -WindowStyle Hidden `
                -RedirectStandardOutput $state.StdOutPath -RedirectStandardError $state.StdErrPath
        }
        finally {
            $env:GODOT_FORGE_WORKER_JOB = $previousJob
        }
        if ($null -eq $process) { throw 'The setup worker did not start.' }
        $state.WorkerProcess = $process
        $state.Timer.Start()
        Update-UiFooter
    }
    catch {
        $state.WorkerBusy = $false
        Show-UiError ('Could not start setup: ' + $_.Exception.Message)
        Set-UiPage -Index 1
    }
}

function Set-UiResetWorkerState {
    $state = $script:UiState
    if ($null -ne $state.Timer) { $state.Timer.Stop() }
    if ($null -ne $state.LogReader) {
        try { $state.LogReader.Dispose() } catch { }
        $state.LogReader = $null
    }
    if ($null -ne $state.LogStream) {
        try { $state.LogStream.Dispose() } catch { }
        $state.LogStream = $null
    }
    $state.WorkerProcess = $null
    $state.WorkerBusy = $false
    $state.WorkerCompleted = $false
    $state.WorkerSuccess = $false
    $state.WorkerCanceled = $false
    $state.WorkerResult = $null
    $state.WorkerStatus = $null
    $state.WorkerStartedAt = $null
}

function Read-UiWorkerLog {
    $state = $script:UiState
    if ([string]::IsNullOrWhiteSpace($state.LogPath) -or -not (Test-Path -LiteralPath $state.LogPath -PathType Leaf)) { return }
    if ($null -eq $state.LogReader) {
        try {
            $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
            $stream = New-Object IO.FileStream($state.LogPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
            $reader = New-Object IO.StreamReader($stream, (New-Object Text.UTF8Encoding($false)), $true)
            $state.LogStream = $stream
            $state.LogReader = $reader
        }
        catch {
            return
        }
    }
    try {
        $text = $state.LogReader.ReadToEnd()
    }
    catch {
        return
    }
    if ([string]::IsNullOrEmpty($text)) { return }

    $box = $state.LogBox
    $atEnd = ($box.TextLength -eq 0) -or ($box.SelectionStart -ge ($box.TextLength - 2))
    $box.AppendText($text)
    if ($box.TextLength -gt 5000000) {
        $keep = $box.Text.Substring($box.TextLength - 3500000)
        $box.Text = "[... earlier log lines trimmed from the viewer; the full file remains on disk ...]`r`n" + $keep
        $atEnd = $true
    }
    if ($atEnd) {
        $box.SelectionStart = $box.TextLength
        $box.ScrollToCaret()
    }
}

function Read-UiWorkerStatus {
    $state = $script:UiState
    if (-not (Test-Path -LiteralPath $state.StatusPath -PathType Leaf)) { return }
    $status = Read-JsonFile $state.StatusPath
    if ($null -eq $status) { return }
    $state.WorkerStatus = $status
    $percent = [int](Get-Prop $status 'percent' 0)
    $stage = [string](Get-Prop $status 'stage' 'Working')
    $message = [string](Get-Prop $status 'message' '')
    Set-UiProgress -Percent $percent -Stage $stage -Message $message
    $stateName = [string](Get-Prop $status 'state' 'running')
    if ($stateName -eq 'failed') { Set-UiStageColor -Color $script:ColorError }
    elseif ($stateName -eq 'success') { Set-UiStageColor -Color $script:ColorSuccess }
}

function Update-UiSetupTick {
    $state = $script:UiState
    if (-not $state.WorkerBusy -and -not $state.WorkerCompleted) { return }
    try {
        Read-UiWorkerLog
        Read-UiWorkerStatus
        if ($null -ne $state.WorkerStartedAt) {
            $span = (Get-Date) - $state.WorkerStartedAt
            $state.ElapsedLabel.Text = ('{0}:{1:00}' -f [int][Math]::Floor($span.TotalMinutes), $span.Seconds)
        }
        if ($null -ne $state.WorkerProcess) {
            $state.WorkerProcess.Refresh()
            if ($state.WorkerProcess.HasExited -and -not $state.WorkerCompleted) {
                Complete-UiWorker -ExitCode $state.WorkerProcess.ExitCode
            }
        }
    }
    catch {
        # Keep the log usable even if a status file is momentarily locked.
    }
}

function Complete-UiWorker {
    param([int]$ExitCode)

    $state = $script:UiState
    if ($state.WorkerCompleted) { return }
    Read-UiWorkerLog
    Read-UiWorkerStatus
    try { $state.LogReader.Dispose() } catch { }
    $state.LogReader = $null
    try { $state.LogStream.Dispose() } catch { }
    $state.LogStream = $null
    $state.Timer.Stop()

    $result = $null
    if (Test-Path -LiteralPath $state.ResultPath -PathType Leaf) {
        $result = Read-JsonFile $state.ResultPath
    }
    if ($null -eq $result) {
        $result = [pscustomobject]@{
            managedBy = $script:AppName
            success = $false
            action = [string]$state.SelectedAction
            message = "The setup worker exited with code $ExitCode but did not write a result file. Review the log."
            installDir = Get-CanonicalPath $state.Fields.InstallDir.Text
            appHome = Get-CanonicalPath $state.Fields.AppHome.Text
            appData = Get-CanonicalPath $state.Fields.AppData.Text
            port = [int]$state.Fields.Port.Value
            exePath = ''
            logPath = ''
            workingLogPath = $state.LogPath
            finishedAt = Get-IsoNow
            error = "Worker exit code $ExitCode"
        }
    }
    $state.WorkerResult = $result
    $success = ([bool](Get-Prop $result 'success' $false)) -and ($ExitCode -eq 0)
    $state.WorkerBusy = $false
    $state.WorkerCompleted = $true
    $state.WorkerSuccess = $success

    if ($success) {
        Set-UiProgress -Percent 100 -Stage 'Complete' -Message ([string](Get-Prop $result 'message' 'Setup completed successfully.'))
        Set-UiStageColor -Color $script:ColorSuccess
        $state.ProgressBar.Value = 100
        $state.PercentLabel.Text = '100%'
        $state.LogBox.AppendText("`r`n[installer] Setup completed successfully.`r`n")
    }
    else {
        $message = [string](Get-Prop $result 'message' 'Setup failed.')
        Set-UiProgress -Percent $state.ProgressBar.Value -Stage 'Setup failed' -Message $message
        Set-UiStageColor -Color $script:ColorError
        $state.LogBox.AppendText("`r`n[installer] ERROR: $message`r`n")
    }
    $archive = [string](Get-Prop $result 'logPath' '')
    if (-not $archive) { $archive = [string](Get-Prop $result 'workingLogPath' $state.LogPath) }
    if ($archive) { $state.LogPathLabel.Text = "Full log file: $archive" }
    $box = $state.LogBox
    $box.SelectionStart = $box.TextLength
    $box.ScrollToCaret()
    Populate-UiReport
    Populate-UiFinish
    Update-UiFooter
}

function Populate-UiReport {
    $state = $script:UiState
    if ($null -eq $state.ReportValues) { return }
    $result = $state.WorkerResult
    $action = if ($result) { [string](Get-Prop $result 'action' $state.SelectedAction) } else { $state.SelectedAction }
    $success = [bool]$state.WorkerSuccess
    if ($null -eq $result) {
        $state.ReportBanner.Text = 'No setup has been run yet.'
        $state.ReportBanner.ForeColor = $script:ColorMuted
        foreach ($key in $state.ReportValues.Keys) { $state.ReportValues[$key].Text = '' }
        return
    }

    if ($success) {
        $state.ReportBanner.Text = if ($action -eq 'Uninstall') { 'Uninstall completed. App Home projects were preserved.' } else { 'Setup completed successfully.' }
        $state.ReportBanner.ForeColor = $script:ColorSuccess
    }
    else {
        $state.ReportBanner.Text = "Setup failed: $([string](Get-Prop $result 'message' 'Unknown error'))"
        $state.ReportBanner.ForeColor = $script:ColorError
    }

    $state.ReportValues.Action.Text = $action
    $state.ReportValues.InstallDir.Text = [string](Get-Prop $result 'installDir' '')
    $state.ReportValues.AppHome.Text = [string](Get-Prop $result 'appHome' '')
    $state.ReportValues.AppData.Text = if ($action -eq 'Uninstall') {
        [string](Get-Prop $result 'appData' '') + $(if ([bool](Get-Prop $result 'appDataRemoved' $false)) { ' (removed)' } else { ' (kept)' })
    } else {
        [string](Get-Prop $result 'appData' '')
    }
    $state.ReportValues.Port.Text = [string](Get-Prop $result 'port' '')
    $state.ReportValues.Editor.Text = [string](Get-Prop $result 'exePath' '')
    $sprite = Get-Prop $result 'spriteSkills' $null
    if ($sprite) {
        $revision = [string](Get-Prop $sprite 'revision' '')
        if ($revision.Length -gt 12) { $revision = $revision.Substring(0, 12) }
        $state.ReportValues.Sprite.Text = ('{0} skills in {1}' -f [int](Get-Prop $sprite 'skills' 0), [string](Get-Prop $sprite 'skillsPath' ''))
        if ($revision) { $state.ReportValues.Sprite.Text += " @ $revision" }
    }
    elseif ($success -and $action -ne 'Uninstall') {
        $state.ReportValues.Sprite.Text = 'not installed'
    }
    else {
        $state.ReportValues.Sprite.Text = ''
    }
    $log = [string](Get-Prop $result 'logPath' '')
    if (-not $log) { $log = [string](Get-Prop $result 'workingLogPath' '') }
    $state.ReportValues.Log.Text = $log
    $notes = @()
    if (-not $success) {
        $notes += 'Partial managed files may remain. Use Repair to clean and retry, or Uninstall to remove them.'
        $notes += 'The full error and command output are in the log file.'
    }
    elseif ($action -eq 'Uninstall') {
        if ([bool](Get-Prop $result 'cleanupScheduled' $false)) { $notes += 'Final folder cleanup is scheduled after the wizard exits.' }
        $unknown = @(Get-Prop $result 'unknownFilesPreserved' @())
        if ($unknown.Count -gt 0) { $notes += 'Unknown files preserved: ' + ($unknown -join ', ') }
        if (-not [bool](Get-Prop $result 'appDataRemoved' $false)) { $notes += 'AppData was kept.' }
        $notes += 'App Home assets were kept.'
    }
    else {
        $notes += 'App Home is separate from the repository and preserved for future repairs.'
        $notes += 'Debug port is used for Godot''s editor debug server.'
    }
    if ([string](Get-Prop $result 'repoRevision' '')) { $notes += "Source revision: $([string](Get-Prop $result 'repoRevision' ''))" }
    if ($sprite) {
        $notes += "Sprite skills: $([string](Get-Prop $sprite 'skillsPath' ''))"
        if (-not [bool](Get-Prop $sprite 'packages' $false)) {
            $notes += 'Sprite Python packages did not install; run Repair or use the Agent Sprite Forge installer for its own runtime.'
        }
    }
    $state.ReportValues.Notes.Text = ($notes -join '  ')
    $state.ReportOpenInstall.Enabled = (Test-Path -LiteralPath ([string](Get-Prop $result 'installDir' '')) -PathType Container)
    $state.ReportOpenHome.Enabled = (Test-Path -LiteralPath ([string](Get-Prop $result 'appHome' '')) -PathType Container)
}

function Populate-UiFinish {
    $state = $script:UiState
    $result = $state.WorkerResult
    if ($null -eq $result) { return }
    $action = [string](Get-Prop $result 'action' $state.SelectedAction)
    $success = [bool]$state.WorkerSuccess
    $runEnabled = $false
    if (-not $success) {
        $state.FinishBadge.Text = 'STOPPED'
        $state.FinishBadge.ForeColor = $script:ColorError
        $state.FinishTitle.Text = 'Setup did not finish.'
        $state.FinishMessage.Text = [string](Get-Prop $result 'message' 'Review the log for details.')
        $state.FinishDetails.Text = "Use Settings to adjust the configuration, then retry. The log file is retained for debugging."
        $state.FinishExit.Enabled = $true
    }
    elseif ($action -eq 'Uninstall') {
        $state.FinishBadge.Text = 'REMOVED'
        $state.FinishBadge.ForeColor = $script:ColorSuccess
        $state.FinishTitle.Text = 'The instance was removed.'
        $state.FinishMessage.Text = 'The checkout, dependencies, and launchers are gone. App Home projects were kept.'
        $state.FinishDetails.Text = "App Home: $([string](Get-Prop $result 'appHome' ''))"
        $state.FinishExit.Enabled = $true
    }
    else {
        $state.FinishBadge.Text = 'READY'
        $state.FinishBadge.ForeColor = $script:ColorSuccess
        $state.FinishTitle.Text = 'Your isolated build is ready.'
        $state.FinishMessage.Text = "Launch the editor, then create or open a project in the App Home. The debug server listens on port $([string](Get-Prop $result 'port' ''))."
        $state.FinishDetails.Text = "Editor: $([string](Get-Prop $result 'exePath' ''))`r`nApp Home: $([string](Get-Prop $result 'appHome' ''))"
        $runEnabled = (Test-Path -LiteralPath ([string](Get-Prop $result 'exePath' '')) -PathType Leaf)
        $state.FinishExit.Enabled = $true
    }
    $state.FinishRun.Enabled = $runEnabled
    if ($runEnabled) {
        $state.FinishRun.BackColor = $script:ColorAccent
        $state.FinishRun.ForeColor = [Drawing.Color]::White
        $state.FinishRun.FlatAppearance.BorderColor = $script:ColorAccent
    }
    else {
        $state.FinishRun.BackColor = $script:ColorFieldLocked
        $state.FinishRun.ForeColor = $script:ColorMuted
        $state.FinishRun.FlatAppearance.BorderColor = $script:ColorBorder
    }
}

function Invoke-UiNext {
    $state = $script:UiState
    switch ($state.CurrentPage) {
        0 { Set-UiPage -Index 1 }
        1 { Start-UiAction }
        2 {
            if ($state.WorkerCompleted) { Set-UiPage -Index 3 }
        }
        3 {
            if ($state.WorkerSuccess) { Set-UiPage -Index 4 }
        }
    }
}

function Invoke-UiBack {
    $state = $script:UiState
    switch ($state.CurrentPage) {
        1 {
            if (-not $state.WorkerBusy) { Set-UiPage -Index 0 }
        }
        2 {
            if ($state.WorkerCompleted -and -not $state.WorkerBusy) {
                Set-UiPage -Index 1
            }
        }
        3 {
            if (-not $state.WorkerBusy) {
                Set-UiPage -Index 1
            }
        }
    }
}

function Invoke-UiCancel {
    $state = $script:UiState
    if ($state.WorkerBusy) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form,
            'Cancel the running setup? Partial files may remain in the install folder and can be removed with Uninstall or retried with Repair.',
            'Cancel setup',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        Stop-UiWorker
        return
    }
    Close-UiForm
}

function Stop-UiWorker {
    $state = $script:UiState
    if ($null -ne $state.WorkerProcess) {
        try {
            $taskkill = Join-Path $env:SystemRoot 'System32\taskkill.exe'
            Start-Process -FilePath $taskkill -ArgumentList @('/PID', [string]$state.WorkerProcess.Id, '/T', '/F') -Wait -WindowStyle Hidden | Out-Null
        }
        catch { }
    }
    $state.Timer.Stop()
    try { if ($null -ne $state.LogReader) { $state.LogReader.Dispose() } } catch { }
    $state.LogReader = $null
    try { if ($null -ne $state.LogStream) { $state.LogStream.Dispose() } } catch { }
    $state.LogStream = $null
    $state.WorkerBusy = $false
    $state.WorkerCompleted = $true
    $state.WorkerSuccess = $false
    $state.WorkerCanceled = $true
    $state.WorkerProcess = $null
    Set-UiProgress -Percent $state.ProgressBar.Value -Stage 'Cancelled' -Message 'Setup was cancelled. Logs were retained for review.'
    Set-UiStageColor -Color $script:ColorError
    $state.LogBox.AppendText("`r`n[installer] Cancelled by the user.`r`n")
    $state.WorkerResult = [pscustomobject]@{
        managedBy = $script:AppName
        success = $false
        action = [string]$state.SelectedAction
        message = 'Setup was cancelled by the user.'
        installDir = Get-CanonicalPath $state.Fields.InstallDir.Text
        appHome = Get-CanonicalPath $state.Fields.AppHome.Text
        appData = Get-CanonicalPath $state.Fields.AppData.Text
        port = [int]$state.Fields.Port.Value
        exePath = ''
        logPath = ''
        workingLogPath = $state.LogPath
        finishedAt = Get-IsoNow
        error = 'Cancelled'
    }
    Populate-UiReport
    Populate-UiFinish
    Update-UiFooter
}

function Copy-UiLog {
    $state = $script:UiState
    $path = ''
    if ($null -ne $state.WorkerResult) {
        $path = [string](Get-Prop $state.WorkerResult 'logPath' '')
        if (-not $path) { $path = [string](Get-Prop $state.WorkerResult 'workingLogPath' '') }
    }
    if (-not $path) { $path = $state.LogPath }
    try {
        $text = ''
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        }
        elseif ($null -ne $state.LogBox -and $state.LogBox.TextLength -gt 0) {
            $text = $state.LogBox.Text
        }
        if ([string]::IsNullOrEmpty($text)) { throw 'The log is empty or not available yet.' }
        [System.Windows.Forms.Clipboard]::SetText($text)
        [System.Windows.Forms.MessageBox]::Show($state.Form, 'The setup log was copied to the clipboard.', 'Log copied', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
    }
    catch {
        Show-UiError ('Could not copy the log: ' + $_.Exception.Message)
    }
}

function Open-UiLog {
    $state = $script:UiState
    $path = ''
    if ($null -ne $state.WorkerResult) {
        $path = [string](Get-Prop $state.WorkerResult 'logPath' '')
        if (-not $path) { $path = [string](Get-Prop $state.WorkerResult 'workingLogPath' '') }
    }
    if (-not $path) { $path = $state.LogPath }
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Show-UiError 'The log file is not available yet.'
        return
    }
    try { Start-Process -FilePath $path | Out-Null } catch { Show-UiError ('Could not open the log: ' + $_.Exception.Message) }
}

function Open-UiFolder {
    param([ValidateSet('Install', 'AppHome')]$Which)

    $state = $script:UiState
    $path = ''
    if ($Which -eq 'Install') {
        if ($state.WorkerResult) { $path = [string](Get-Prop $state.WorkerResult 'installDir' '') }
        if (-not $path) { $path = Get-CanonicalPath $state.Fields.InstallDir.Text }
    }
    else {
        if ($state.WorkerResult) { $path = [string](Get-Prop $state.WorkerResult 'appHome' '') }
        if (-not $path) { $path = Get-CanonicalPath $state.Fields.AppHome.Text }
    }
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Container)) {
        Show-UiError 'That folder does not exist.'
        return
    }
    try {
        Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList ('"' + $path + '"') | Out-Null
    }
    catch { Show-UiError ('Could not open the folder: ' + $_.Exception.Message) }
}

function Run-UiInstance {
    $state = $script:UiState
    if ($null -eq $state.WorkerResult) { return }
    $root = [string](Get-Prop $state.WorkerResult 'installDir' '')
    $launch = Join-Path $root 'Launch.bat'
    if (-not (Test-Path -LiteralPath $launch -PathType Leaf)) {
        Show-UiError "Launch.bat was not found in:`r`n$root"
        return
    }
    try {
        Start-Process -FilePath $launch -WorkingDirectory $root | Out-Null
        $state.Closing = $true
        $state.Form.Close()
    }
    catch {
        Show-UiError ('Could not launch Godot: ' + $_.Exception.Message)
    }
}

function Close-UiForm {
    $script:UiState.Closing = $true
    $script:UiState.Form.Close()
}

function Invoke-UiFormClosing {
    param([System.Windows.Forms.FormClosingEventArgs]$EventArgs)

    $state = $script:UiState
    if ($state.Closing) { return }
    if ($state.WorkerBusy) {
        $answer = [System.Windows.Forms.MessageBox]::Show(
            $state.Form,
            'A setup is still running. Cancel it and exit?',
            'Setup is running',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) {
            $EventArgs.Cancel = $true
            return
        }
        try {
            if ($null -ne $state.WorkerProcess) {
                $taskkill = Join-Path $env:SystemRoot 'System32\taskkill.exe'
                Start-Process -FilePath $taskkill -ArgumentList @('/PID', [string]$state.WorkerProcess.Id, '/T', '/F') -Wait -WindowStyle Hidden | Out-Null
            }
        }
        catch { }
        $state.WorkerBusy = $false
        $state.Closing = $true
    }
}

function Close-UiRuntime {
    $state = $script:UiState
    if ($null -ne $state.Timer) { $state.Timer.Stop() }
    if ($null -ne $state.LogReader) { try { $state.LogReader.Dispose() } catch { } }
    if ($null -ne $state.LogStream) { try { $state.LogStream.Dispose() } catch { } }
    if (-not $state.WorkerBusy -and $state.JobDir -and (Test-Path -LiteralPath $state.JobDir -PathType Container)) {
        $archive = ''
        if ($null -ne $state.WorkerResult) {
            $archive = [string](Get-Prop $state.WorkerResult 'logPath' '')
        }
        try {
            if ($archive -and (Test-Path -LiteralPath $archive -PathType Leaf)) {
                Remove-Item -LiteralPath $state.JobDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            else {
                foreach ($name in @('config.json', 'job.json', 'worker.ps1', 'status.json', 'result.json', 'worker.stdout.log', 'worker.stderr.log')) {
                    $target = Join-Path $state.JobDir $name
                    if (Test-Path -LiteralPath $target) {
                        Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
                    }
                }
            }
        }
        catch { }
    }
}

function Show-UiError {
    param([string]$Message)
    [void][System.Windows.Forms.MessageBox]::Show(
        $script:UiState.Form,
        $Message,
        'Godot Forge',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    )
}

function Browse-UiField {
    param([string]$Field)

    $state = $script:UiState
    $box = $state.Fields[$Field]
    if ($null -eq $box) { return }
    if ($Field -eq 'Imported') {
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Choose an imported source archive'
        $dialog.Filter = 'Zip archives (*.zip)|*.zip|All files (*.*)|*.*'
        $dialog.CheckFileExists = $true
        $dialog.Multiselect = $false
        if ($box.Text -and (Test-Path -LiteralPath $box.Text -PathType Leaf)) {
            $dialog.InitialDirectory = Split-Path -Parent (Get-CanonicalPath $box.Text)
        }
        if ($dialog.ShowDialog($state.Form) -eq [System.Windows.Forms.DialogResult]::OK) {
            $box.Text = $dialog.FileName
        }
        $dialog.Dispose()
        return
    }

    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.ShowNewFolderButton = $true
    if ($Field -eq 'InstallDir') {
        $dialog.Description = 'Choose the instance install directory (for example C:\Godot-Fork).'
        $current = Get-CanonicalPath $box.Text
        if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        elseif ($current) {
            $parent = Split-Path -Parent $current
            if ($parent -and (Test-Path -LiteralPath $parent -PathType Container)) { $dialog.SelectedPath = $parent }
        }
    }
    elseif ($Field -eq 'AppHome') {
        $dialog.Description = 'Choose the App Home under your user profile. Projects and assets live here.'
        $current = Get-CanonicalPath $box.Text
        if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        else { $dialog.SelectedPath = $env:USERPROFILE }
    }
    elseif ($Field -eq 'AppData') {
        $dialog.Description = 'Choose a dedicated per-instance folder under LocalAppData.'
        $current = Get-CanonicalPath $box.Text
        if ($current -and (Test-Path -LiteralPath $current -PathType Container)) { $dialog.SelectedPath = $current }
        else { $dialog.SelectedPath = $env:LOCALAPPDATA }
    }
    if ($dialog.ShowDialog($state.Form) -eq [System.Windows.Forms.DialogResult]::OK) {
        $box.Text = $dialog.SelectedPath
        if ($Field -eq 'InstallDir') {
            Update-UiInstallDefaults
            if ($state.SelectedAction -ne 'Install') { Try-UiLoadInstance -Announce:$false | Out-Null }
        }
    }
    $dialog.Dispose()
}

function Auto-UiDetectPort {
    $state = $script:UiState
    try {
        $reserved = @()
        try { $reserved = @(Get-ReservedPorts) } catch { }
        $port = Find-FreePort -Start $script:DefaultStartPort -Reserved $reserved
        $state.Fields.Port.Value = [Math]::Max([int]$state.Fields.Port.Minimum, [Math]::Min([int]$state.Fields.Port.Maximum, $port))
        $state.ConfigStateLabel.Text = "Detected free port $port."
        $state.ConfigStateLabel.ForeColor = $script:ColorSuccess
    }
    catch {
        Show-UiError ('Could not find a free TCP port: ' + $_.Exception.Message)
    }
}

function Start-InstallerUi {
    $form = New-InstallerUi
    Apply-UiStartupContext
    [void]$form.ShowDialog()
    $form.Dispose()
}

function Save-UiScreenshot {
    param(
        [System.Windows.Forms.Form]$Form,
        [string]$Path
    )
    $bitmap = New-Object Drawing.Bitmap($Form.Width, $Form.Height)
    try {
        $Form.DrawToBitmap($bitmap, (New-Object Drawing.Rectangle(0, 0, $bitmap.Width, $bitmap.Height)))
        $bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $bitmap.Dispose()
    }
}

function Invoke-UiSmokeTest {
    Initialize-UiTheme
    $form = New-InstallerUi
    $form.Show()
    [System.Windows.Forms.Application]::DoEvents()
    $outDir = [string]$env:GODOT_FORGE_SMOKE_OUT
    if ([string]::IsNullOrWhiteSpace($outDir)) { $outDir = Join-Path $env:TEMP 'godot-forge-ui-smoke' }
    Ensure-Directory $outDir
    try {
        Set-UiPage -Index 0
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page1-action.png')

        Set-UiPage -Index 1
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page2-config.png')

        # The configuration page scrolls; capture the bottom so the optional sprite
        # component section is part of the smoke output too.
        $flow = $script:UiState.ConfigFlow
        if ($null -ne $flow) {
            $maxY = [Math]::Max(0, $flow.DisplayRectangle.Height - $flow.ClientSize.Height)
            $flow.AutoScrollPosition = New-Object System.Drawing.Point(0, $maxY)
            [System.Windows.Forms.Application]::DoEvents()
            Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page2-config-bottom.png')
            $flow.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
            [System.Windows.Forms.Application]::DoEvents()
        }

        Set-UiAction -Action 'Repair'
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page2-repair.png')

        Set-UiAction -Action 'Install'
        Set-UiPage -Index 2
        $script:UiState.LogBox.Text = "[2026-11-27 02:30:00] [INFO] Godot Forge 1.0.0`r`n[2026-11-27 02:30:01] [INFO] Action: Install`r`n[2026-11-27 02:30:02] [INFO] Downloading portable Python 3.14.2...`r`n[2026-11-27 02:30:08] [INFO] Download complete.`r`n[2026-11-27 02:30:10] [INFO] Cloning repository...`r`n[2026-11-27 02:30:20] [INFO] Compiling with the isolated MinGW toolchain.`r`n"
        Set-UiProgress -Percent 55 -Stage 'Compiling Godot' -Message 'Building the editor. This can take 30-90 minutes on a typical PC.'
        $script:UiState.ElapsedLabel.Text = '12:34'
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page3-progress.png')

        $script:UiState.WorkerResult = [pscustomobject]@{
            managedBy = $script:AppName
            success = $true
            action = 'Install'
            message = 'Installation completed successfully.'
            installDir = 'C:\Godot'
            appHome = (Join-Path $env:USERPROFILE 'Godot')
            appData = (Join-Path $env:LOCALAPPDATA 'Godot\Godot')
            port = 7007
            exePath = 'C:\Godot\repo\bin\godot.windows.editor.x86_64.exe'
            repoRevision = 'abc1234'
            logPath = 'C:\Godot\logs\install-20261127-023000.log'
            appDataRemoved = $false
            cleanupScheduled = $false
            unknownFilesPreserved = @()
            finishedAt = Get-IsoNow
        }
        $script:UiState.WorkerSuccess = $true
        $script:UiState.WorkerCompleted = $true
        Populate-UiReport
        Populate-UiFinish
        Set-UiPage -Index 3
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page4-report.png')

        Set-UiPage -Index 4
        [System.Windows.Forms.Application]::DoEvents()
        Save-UiScreenshot -Form $form -Path (Join-Path $outDir 'page5-finish.png')
    }
    finally {
        $form.Close()
        $form.Dispose()
    }
    return $outDir
}


if ($MyInvocation.InvocationName -ne '.') {
    if (-not [Environment]::Is64BitOperatingSystem) {
        try {
            Add-Type -AssemblyName System.Windows.Forms | Out-Null
            [void][System.Windows.Forms.MessageBox]::Show(
                'Godot Forge requires 64-bit Windows 10 or 11.',
                'Godot Forge',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            )
        }
        catch {
            try { [Console]::Error.WriteLine('Godot Forge requires 64-bit Windows 10 or 11.') } catch { }
        }
        exit 1
    }

    if ($WorkerMode -or $env:GODOT_FORGE_WORKER_JOB) {
        $exitCode = 1
        try {
            $exitCode = Invoke-WorkerEntry
        }
        catch {
            $exitCode = 1
        }
        exit $exitCode
    }

    if ($env:GODOT_FORGE_UI_SMOKE -eq '1') {
        try {
            $out = Invoke-UiSmokeTest
            Write-Output ("UI smoke screenshots written to: " + $out)
            exit 0
        }
        catch {
            try { [Console]::Error.WriteLine($_.Exception.Message) } catch { }
            exit 1
        }
    }

    try {
        Start-InstallerUi
        exit 0
    }
    catch {
        $message = $_.Exception.Message
        try {
            Add-Type -AssemblyName System.Windows.Forms | Out-Null
            [void][System.Windows.Forms.MessageBox]::Show(
                ("The installer could not start.`r`n`r`n" + $message),
                'Godot Forge',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            )
        }
        catch {
            try { [Console]::Error.WriteLine($message) } catch { }
        }
        exit 1
    }
}



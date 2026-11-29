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

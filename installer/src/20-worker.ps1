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

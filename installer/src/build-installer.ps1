param(
    [string]$OutputPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'installer.bat')
)

$ErrorActionPreference = 'Stop'
$sourceDir = $PSScriptRoot
$parts = @(
    '00-header.ps1',
    '10-common.ps1',
    '20-worker.ps1',
    '30-ui.ps1',
    '40-main.ps1'
)

$builder = New-Object System.Text.StringBuilder
foreach ($part in $parts) {
    $path = Join-Path $sourceDir $part
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing source part: $path"
    }
    [void]$builder.AppendLine((Get-Content -LiteralPath $path -Raw))
    [void]$builder.AppendLine()
}
$payload = $builder.ToString()
$nonAscii = [regex]::Matches($payload, '[^\x00-\x7F]')
if ($nonAscii.Count -gt 0) {
    $sample = ($nonAscii | Select-Object -First 8 | ForEach-Object { $_.Value }) -join ' '
    throw "The PowerShell payload contains non-ASCII characters: $sample"
}
if ($payload.Contains('#___GODOT_FORGE_PS_BELOW___')) {
    throw 'The payload contains the embed marker.'
}

$header = @'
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

'@

$header = ($header -replace "`r`n", "`n") -replace "`n", "`r`n"
$payload = ($payload -replace "`r`n", "`n") -replace "`n", "`r`n"
$output = $header + $payload
$encoding = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($OutputPath, $output, $encoding)
Write-Output "Wrote $OutputPath ($((Get-Item -LiteralPath $OutputPath).Length) bytes)."

$checkScript = Join-Path $env:TEMP ('godot-forge-parse-' + [Guid]::NewGuid().ToString('N') + '.ps1')
[IO.File]::WriteAllText($checkScript, $payload, (New-Object System.Text.UTF8Encoding($false)))
$tokens = $null
$parseErrors = $null
[System.Management.Automation.Language.Parser]::ParseFile($checkScript, [ref]$tokens, [ref]$parseErrors) | Out-Null
Remove-Item -LiteralPath $checkScript -Force -ErrorAction SilentlyContinue
if ($parseErrors.Count -gt 0) {
    foreach ($errorItem in $parseErrors) {
        Write-Error ("Line " + $errorItem.Extent.StartLineNumber + ": " + $errorItem.Message)
    }
    throw 'The generated PowerShell payload has parse errors.'
}
Write-Output 'PowerShell payload parse: OK'

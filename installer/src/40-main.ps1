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

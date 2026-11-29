# Godot Forge installer

`installer.bat` is a self-contained Windows wizard that installs a Godot source fork and builds a runnable Windows editor. Each install is isolated so multiple forks or imported repositories can coexist.

Defaults:

- Fork: `https://github.com/AonzOG/godot.git`
- Upstream: `https://github.com/godotengine/godot.git`
- Install directory: `C:\Godot`
- App Home: `C:\Users\<you>\Godot`
- AppData: `C:\Users\<you>\AppData\Local\Godot\Godot`
- Debug port: first free port at or above `7007`

You can change every path and URL in the wizard.

## Quick start

1. Double-click `installer.bat`. Windows PowerShell 5.1 is used; no separate installer framework is needed.
2. Choose **Install**, **Repair**, or **Uninstall**.
3. Set the install directory, App Home, AppData directory, repository URLs, and port. Optionally tick **Agent Sprite Forge skills** and choose the sprite project folder.
4. Wait for the clone, portable toolchain download, and build. The live log is copyable.
5. Review the report, then use **Run** or **Exit** on the final page.

A first build usually takes 30-90 minutes and needs a working internet connection. The wizard requires at least 10 GB free on the install volume (20 GB recommended) and 64-bit Windows 10 or 11.

## The five pages

1. **Action** - Install, Repair, or Uninstall.
2. **Configuration** - Paths, upstream/fork/imported repository, optional branch or tag, debug port with an **Auto-detect** button, and the optional Agent Sprite Forge skills component.
3. **Install and build** - Live copyable log, progress, dependency setup, and compilation.
4. **Report** - Paths, editor binary, log location, and recovery notes.
5. **Finish** - **Run** starts `Launch.bat`; **Exit** closes the wizard.

## What is installed

The installer keeps its dependencies inside the selected install directory:

- Godot source in `repo\`, cloned shallowly (or imported from a folder/.zip/Git URL). The upstream URL is added as the Git remote `upstream`.
- Portable Python 3.14.2 and SCons 4.11.1 in `tools\`.
- A portable MinGW-w64 GCC toolchain in `tools\mingw64\`.
- MinGit in `tools\git\` if Git is not already available on the machine.
- The built editor in `repo\bin\`.
- Configuration, logs, generated launchers, and an installer copy in the instance folder.
- Optionally, the Agent Sprite Forge skills component in `components\sprite-skills\` (see below).

It does not install packages globally, modify the system `PATH`, create services, write shortcuts, or require administrator rights. If an existing system Git is found, it is reused rather than duplicated.

The build profile is a Windows x86_64 editor. To avoid extra system SDKs, these optional features are disabled: Direct3D 12, AccessKit, and ANGLE. Vulkan and OpenGL rendering remain available. C#/.NET support and export templates are not built.

## Optional: Agent Sprite Forge skills

The configuration page has an opt-in section for [Agent Sprite Forge](https://github.com/0x0funky/agent-sprite-forge), a set of five agent skills that generate 2D characters, sprite sheets, maps and FX from prompts. It is off by default: it adds roughly 300 MB and a few minutes to the first install.

When enabled, the component reuses what the instance already has instead of downloading a second toolchain:

- The pinned portable Python is **copied** to `components\sprite-skills\python\`, so `numpy`, `Pillow` and `scipy` never land in the build's `site-packages`.
- The portable Git (or the system Git) clones the skills repository sparsely: `skills`, `shared` and `tools` only, about 8 MB instead of ~100 MB of showcase media.
- pip is bootstrapped from a pinned wheel and installs the three packages into that copied runtime.
- ffmpeg 9.0.2 is downloaded once into `components\sprite-skills\ffmpeg\` for the video-derived sprite sets.

The five skills are installed together into `<sprite project folder>\.agents\skills` (the folder defaults to `<App Home>\sprite-project` and can be changed). They must stay together because they call each other's scripts by relative path. A short `SPRITE-FORGE.md` in that folder records the paths and example prompts.

Image generation itself needs a route: an API key (`OPENAI_API_KEY`, `GOOGLE_API_KEY`, `XAI_API_KEY`, `ARK_API_KEY` or `FAL_KEY`) or a signed-in Codex/Grok CLI. Without one the skills fall back to code-drawn art, which needs no model.

Repair reinstalls the component; Uninstall removes `components\` and keeps the sprite project folder. If pip cannot find a wheel for the portable Python version, the skills are still installed and the report says the packages did not install, rather than failing the whole Godot setup.

## Generated files

After a successful install, the instance folder contains:

- `Launch.bat` - starts the built editor with isolated data and the configured port.
- `Repair.bat` - removes the managed checkout/toolchain and rebuilds, keeping the App Home.
- `Uninstall.bat` - removes the managed checkout, dependencies, and launchers, keeping the App Home.
- `instance.json` - instance configuration used by the launchers.
- `manifest.json` - build/toolchain record.
- `README.txt` - a copy of the instance-specific notes.
- `engine\installer.bat` - the embedded installer used by Repair/Uninstall.
- `logs\` - archived install/repair logs.
- `repo\` and `tools\` - source and local toolchain.

If an install fails after the config is written, `Repair.bat` and `Uninstall.bat` are already present so the partial instance can be cleaned up.

## Coexistence: paths and ports

Instances are validated against each other using a small registry at `%LOCALAPPDATA%\GodotForge\instances.json` (or `%PUBLIC%\GodotForge` if LocalAppData itself is redirected into OneDrive).

To run multiple forks at the same time:

- Use a different install directory for each instance.
- Use a different App Home under your user profile for each instance.
- Use a different AppData folder under LocalAppData for each instance.
- Use a different port for each instance. **Auto-detect** skips ports reserved by other Godot Forge instances and ports currently in use.

The port is passed to Godot's editor debug server as `--debug-server tcp://127.0.0.1:<port>`. It is a TCP debug port, not a web UI. If the configured port is busy when `Launch.bat` runs, the launcher chooses a nearby free port and updates `instance.json`.

`Launch.bat` isolates each instance's editor settings and `user://` data by redirecting `APPDATA`, `LOCALAPPDATA`, `TEMP`, and `TMP` to that instance's AppData folder. It also puts the local toolchain on the child process `PATH` without changing the system `PATH`.

## App Home and AppData

- **App Home** holds projects and assets. It is never deleted by Repair, and Uninstall always keeps it. Put game projects and assets here, not inside the managed `repo\` checkout.
- **AppData** holds isolated editor settings, caches, and project `user://` data. Repair keeps it. Uninstall keeps it by default; the wizard offers an opt-in checkbox to remove it.

Repair removes and re-downloads the checkout and portable toolchain, then rebuilds. Existing App Home projects, AppData, and any unknown files at the top level of the install folder are left alone. Changes made inside the managed `repo\` checkout are not preserved by Repair.

Uninstall removes managed files only. If the install folder contains files that the installer did not create, those files are preserved and the folder is kept.

## OneDrive rule

The installer never forces files into OneDrive:

- OneDrive destinations are rejected for the install directory, App Home, and AppData.
- Temporary files, downloads, caches, Git home/config, and Python/SCons build scratch space are redirected to local non-OneDrive folders, normally inside the install directory or `%LOCALAPPDATA%\GodotForge`.
- The batch bootstrap temporarily points `TEMP` and `TMP` at a local non-OneDrive folder before PowerShell starts.
- No files are placed in Desktop, Documents, or another location implicitly; only the paths you explicitly select are used, and OneDrive destinations are rejected.

If OneDrive holds your whole profile or LocalAppData, choose local paths that are outside the synced root, or move LocalAppData/your profile out of OneDrive before installing.

## Logs and debugging

The page 3 log is a normal selectable text box and has a **Copy log** button. Full logs are archived to:

- Install/Repair: `<install>\logs\`
- Uninstall: `<AppHome>\.godot-forge\logs\`

The worker also writes temporary `worker.stdout.log` and `worker.stderr.log` while the wizard is open. When the wizard closes, the run folder is deleted after its log has been archived. If archiving failed, only the log is kept and the sensitive job files are removed.

Common failures:

- **Download checksum mismatch** - delete the partial file in `tools\downloads` and retry (or run Repair).
- **Port in use** - use **Auto-detect**, or stop the process using the port.
- **Repository URL/credentials** - interactive credential prompts are disabled. Use a public URL or import a local checkout/zip. Private repositories may require an imported local clone or archive.
- **Compiler/build failure** - copy the log. The worker auto-sizes parallel compile jobs based on available memory and CPU; low-memory machines build more slowly but avoid excessive parallelism.
- **Antivirus** - scanning build outputs can slow a build significantly. An exclusion for the install folder is optional and is not created by the installer.
- **Disk space** - the source, downloads, portable tools, and object files share the install volume.
- **Sprite skills component** - if the report says the sprite Python packages did not install, the copied runtime has no matching wheel; the five skills are still in place and the Agent Sprite Forge installer can provide its own runtime. Run Repair after a network failure to retry the ffmpeg download.

## Requirements

- Windows 10 or 11, 64-bit.
- Windows PowerShell 5.1 (included with Windows).
- Internet access to GitHub, python.org, PyPI, and the selected Git remote.
- At least 10 GB free (20 GB recommended), more for large forks.
- A writable install folder. The installer does not request elevation; if `C:\Godot` is not writable by your account, choose another folder or run the installer elevated.

## Source and rebuild

`installer.bat` is the deliverable. The editable PowerShell source is split under `src\`; regenerate the single-file installer with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\src\build-installer.ps1
```

The build script enforces ASCII-safe embedded PowerShell and validates the generated payload with the PowerShell parser.

## Security notes

- Python, SCons, and the fallback toolchain assets are checksum-verified where a published SHA256 is available.
- The optional sprite component pins its ffmpeg archive (gyan.dev, GPLv3), its pip wheel and its skills repository URL, and verifies every download against the recorded SHA256 before unpacking.
- The GitHub API is used to select current MinGit/winlibs release assets when possible, with pinned fallback URLs.
- Repository URLs are stored locally in `instance.json` and `manifest.json` (manifest URLs are redacted). Avoid putting long-lived access tokens in a URL; use Git's credential mechanism instead.
- Building source executes that repository's `SConstruct` and other build scripts. Only install forks and imported archives that you trust.
- The installer is a batch/PowerShell tool and is not code-signed. Review the source if your environment requires signed software.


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

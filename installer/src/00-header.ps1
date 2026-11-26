param(
    [switch]$WorkerMode
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:AppName = 'Godot Forge'
$script:InstallerVersion = '1.0.0'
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

$script:SafeBaseDir = $null
$script:OneDriveRoots = $null
$script:CurrentLogPath = $null
$script:EngineScriptPath = [string]$PSCommandPath

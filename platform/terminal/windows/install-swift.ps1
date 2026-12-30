# Installs what a Swift build needs on Windows ARM64: Git, Visual Studio Build Tools (C++ tools + Windows SDK), Swift 6.4.4.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$dir = "C:\swift-setup"
New-Item -ItemType Directory -Force $dir | Out-Null
function Step($name) { "{0}  {1}" -f (Get-Date -Format "HH:mm:ss"), $name }

Step "download git"
Invoke-WebRequest "https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/Git-2.56.1.2-arm64.exe" -OutFile "$dir\git.exe"
Step "install git"
$p = Start-Process "$dir\git.exe" -ArgumentList "/VERYSILENT","/NORESTART","/SUPPRESSMSGBOXES" -Wait -PassThru
Step "git exit $($p.ExitCode)"

Step "download build tools"
Invoke-WebRequest "https://aka.ms/vs/17/release/vs_BuildTools.exe" -OutFile "$dir\vs_BuildTools.exe"
Step "install build tools (long)"
$p = Start-Process "$dir\vs_BuildTools.exe" -ArgumentList "--quiet","--wait","--norestart","--nocache",
  "--add","Microsoft.VisualStudio.Component.VC.Tools.ARM64",
  "--add","Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
  "--add","Microsoft.VisualStudio.Component.Windows11SDK.22621" -Wait -PassThru
Step "build tools exit $($p.ExitCode)"

Step "download swift"
Invoke-WebRequest "https://download.swift.org/swift-6.4.4-release/windows10-arm64/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE-windows10-arm64.exe" -OutFile "$dir\swift.exe"
Step "install swift"
$p = Start-Process "$dir\swift.exe" -ArgumentList "/install","/quiet","/norestart" -Wait -PassThru
Step "swift exit $($p.ExitCode)"
Step "finished"

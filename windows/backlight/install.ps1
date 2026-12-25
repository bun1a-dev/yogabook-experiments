# Compiles YogaBacklight.cs with the C# compiler that is part of Windows and starts it with the system.
# Run in PowerShell as administrator:  powershell -ExecutionPolicy Bypass -File install.ps1
$ErrorActionPreference = 'Stop'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(544)) { throw 'Run this as administrator' }
$dir = "$env:ProgramFiles\YogaBacklight"
New-Item -ItemType Directory -Force $dir | Out-Null
Stop-ScheduledTask -TaskName YogaBacklight -ErrorAction SilentlyContinue
Get-Process YogaBacklight -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 1

$net = "$env:windir\Microsoft.NET\Framework64\v4.0.30319"
$gac = "$env:windir\Microsoft.NET\assembly\GAC_MSIL"
$winmd = "$env:windir\System32\WinMetadata"
$refs = @("$net\System.Management.dll", "$net\System.Runtime.WindowsRuntime.dll", "$winmd\Windows.Devices.winmd", "$winmd\Windows.Foundation.winmd")
foreach ($name in 'System.Runtime', 'System.Runtime.InteropServices.WindowsRuntime') {
    $dll = Get-ChildItem "$gac\$name" -Recurse -Filter "$name.dll" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($dll) { $refs += $dll.FullName }
}
& "$net\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ "/out:$dir\YogaBacklight.exe" @($refs | ForEach-Object { "/r:$_" }) "$PSScriptRoot\YogaBacklight.cs"
if ($LASTEXITCODE -ne 0) { throw 'compilation failed' }

$action = New-ScheduledTaskAction -Execute "$dir\YogaBacklight.exe"
$trigger = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName YogaBacklight -Action $action -Trigger $trigger -Settings $settings -User SYSTEM -RunLevel Highest -Force | Out-Null
Start-ScheduledTask -TaskName YogaBacklight
"Installed, log: $dir\YogaBacklight.log"

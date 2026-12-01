# Activity Board signage installer (ASCII only on purpose)
# Run in PowerShell on the signage PC:
#   irm https://lotusren358.github.io/activity-board/setup/install.ps1 | iex
$ErrorActionPreference = 'Stop'
$Base = 'https://lotusren358.github.io/activity-board'
$Root = 'C:\signage'
$TaskName = 'ActivityBoardSignage'

Write-Host '== Activity Board signage setup =='
New-Item -ItemType Directory -Force -Path $Root | Out-Null

# 1) runner script (always refreshed)
$stamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
Invoke-WebRequest -UseBasicParsing -Uri "$Base/setup/signage.ps1?t=$stamp" -OutFile "$Root\signage.ps1"
Write-Host 'runner script: OK'

# 2) config (kept if it already exists)
$cfgPath = "$Root\config.json"
if (-not (Test-Path $cfgPath)) {
    $cfg = @'
{
  "days": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
  "on": "08:00",
  "off": "20:00",
  "leftIsA": true,
  "urlA": "https://lotusren358.github.io/activity-board/#signage-a",
  "urlB": "https://lotusren358.github.io/activity-board/#signage-b"
}
'@
    Set-Content -Path $cfgPath -Value $cfg -Encoding ASCII
    Write-Host 'config.json: created (default 08:00-20:00, Mon-Sat)'
} else {
    $txt = Get-Content $cfgPath -Raw
    if ($txt -match '"off":\s*"18:00"') {
        $txt = $txt -replace '"off":\s*"18:00"', '"off": "20:00"'
        Set-Content -Path $cfgPath -Value $txt -Encoding ASCII
        Write-Host 'config.json: closing time updated 18:00 -> 20:00'
    } else {
        Write-Host 'config.json: kept as is'
    }
}

# 3) hidden launcher (no console flash every 5 minutes)
$vbs = "$Root\run.vbs"
$vbsText = 'CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\signage\signage.ps1 -Mode ensure", 0, False'
Set-Content -Path $vbs -Value $vbsText -Encoding ASCII

# 4) power settings: never sleep, never blank the screen by itself
powercfg /change monitor-timeout-ac 0 | Out-Null
powercfg /change standby-timeout-ac 0 | Out-Null
powercfg /change hibernate-timeout-ac 0 | Out-Null
Write-Host 'power settings: sleep OFF'

# 5) scheduled task: at sign-in, then every 5 minutes
$action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "//B //Nologo `"$vbs`""
$t1 = New-ScheduledTaskTrigger -AtLogOn
$t2 = New-ScheduledTaskTrigger -Once -At (Get-Date).Date -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 3650)
$me = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
$principal = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
try {
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($t1, $t2) -Principal $principal -Settings $settings -Force | Out-Null
    Write-Host "scheduled task '$TaskName': OK (sign-in + every 5 min, user $me)"
} catch {
    Write-Host 'sign-in trigger needs administrator rights; using the Startup folder instead'
    try {
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $t2 -Principal $principal -Settings $settings -Force | Out-Null
        Copy-Item -Path $vbs -Destination (Join-Path ([Environment]::GetFolderPath('Startup')) 'ActivityBoardSignage.vbs') -Force
        Write-Host "scheduled task '$TaskName': OK (every 5 min + Startup folder, user $me)"
    } catch {
        Write-Host 'FAILED: please open the terminal as Administrator and run this again.'
        throw
    }
}

# 6) run once now
Start-ScheduledTask -TaskName $TaskName
Write-Host ''
Write-Host 'Done. Within a few seconds the signage appears if now is inside opening hours.'
Write-Host "Edit hours: notepad $cfgPath"
Write-Host "Log:        notepad $Root\signage.log"
Write-Host "Force show: powershell -File $Root\signage.ps1 -Mode start"
Write-Host "Uninstall:  Unregister-ScheduledTask -TaskName $TaskName -Confirm:`$false"

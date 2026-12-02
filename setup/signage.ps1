# Activity Board signage runner (ASCII only on purpose)
# Modes: ensure (default, run every 5 min) | start (force on) | stop (force off)
param([string]$Mode = 'ensure')

$ErrorActionPreference = 'Continue'
$Root = 'C:\signage'
$LogFile = Join-Path $Root 'signage.log'
$StateFile = Join-Path $Root 'state.txt'

function Write-Log([string]$m) {
    try {
        if ((Test-Path $LogFile) -and ((Get-Item $LogFile).Length -gt 500KB)) {
            Move-Item $LogFile "$LogFile.old" -Force
        }
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $m" | Add-Content -Path $LogFile
    } catch {}
}

try {
    $Cfg = Get-Content (Join-Path $Root 'config.json') -Raw | ConvertFrom-Json
} catch {
    Write-Log "config.json unreadable: $_"
    exit 1
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class SigWin {
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern void mouse_event(int f, int dx, int dy, int d, int e);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
}
"@

function Test-InHours {
    $now = Get-Date
    $dow = $now.DayOfWeek.ToString().Substring(0, 3)
    if (@($Cfg.days) -notcontains $dow) { return $false }
    $on = [datetime]::ParseExact($Cfg.on, 'HH:mm', $null).TimeOfDay
    $off = [datetime]::ParseExact($Cfg.off, 'HH:mm', $null).TimeOfDay
    $t = $now.TimeOfDay
    return ($t -ge $on -and $t -lt $off)
}

function Get-KioskProcs([string]$tag) {
    $pattern = "*user-data-dir=$Root\$tag*"
    Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" |
        Where-Object { $_.CommandLine -like $pattern }
}

function Stop-Kiosk([string]$tag) {
    Get-KioskProcs $tag | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
}

function Find-Chrome {
    $c = @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
    )
    $c | Where-Object { Test-Path $_ } | Select-Object -First 1
}

function Start-Kiosk([string]$chrome, [string]$tag, [string]$url, $screen) {
    $b = $screen.Bounds
    $a = @(
        '--kiosk',
        "--user-data-dir=$Root\$tag",
        "--window-position=$($b.X),$($b.Y)",
        "--window-size=$($b.Width),$($b.Height)",
        '--no-first-run',
        '--no-default-browser-check',
        '--noerrdialogs',
        '--disable-infobars',
        '--disable-session-crashed-bubble',
        '--hide-crash-restore-bubble',
        '--disable-features=Translate',
        '--force-device-scale-factor=1',
        '--autoplay-policy=no-user-gesture-required',
        '--new-window',
        $url
    )
    Start-Process -FilePath $chrome -ArgumentList $a
    Write-Log "launched $tag on screen at X=$($b.X) size=$($b.Width)x$($b.Height)"
}

function Wake-Display {
    [SigWin]::mouse_event(1, 1, 1, 0, 0)
    Start-Sleep -Milliseconds 300
    [SigWin]::mouse_event(1, -1, -1, 0, 0)
}

function Set-State([string]$s) { Set-Content -Path $StateFile -Value $s }
function Get-State { if (Test-Path $StateFile) { (Get-Content $StateFile -Raw).Trim() } else { '' } }

$inHours = Test-InHours
if ($Mode -eq 'start') { $inHours = $true }
if ($Mode -eq 'stop') { $inHours = $false }

$screenOff = ($Cfg.screenOff -eq $true)
$BlackUrl = 'data:text/html,<body%20style=background:%23000;cursor:none>'

function Get-Screens { @([System.Windows.Forms.Screen]::AllScreens | Sort-Object { $_.Bounds.X }) }

if ($inHours) {
    if ((Get-State) -eq 'black') {
        Stop-Kiosk 'a'
        Stop-Kiosk 'b'
        Start-Sleep -Seconds 2
        Write-Log 'leaving black mode'
    }
    $needA = (@(Get-KioskProcs 'a').Count -eq 0)
    $needB = (@(Get-KioskProcs 'b').Count -eq 0)
    if ($needA -or $needB) {
        $screens = @([System.Windows.Forms.Screen]::AllScreens | Sort-Object { $_.Bounds.X })
        if ($screens.Count -lt 2) {
            Write-Log "only $($screens.Count) screen(s) found, not launching"
            exit 0
        }
        $chrome = Find-Chrome
        if (-not $chrome) { Write-Log 'chrome.exe not found'; exit 1 }
        if ((Get-State) -ne 'on') { Wake-Display }
        # minimize every other window so that the signage windows end up in front
        try { (New-Object -ComObject Shell.Application).MinimizeAll() } catch {}
        Start-Sleep -Milliseconds 800
        $left = $screens[0]
        $right = $screens[$screens.Count - 1]
        if ($Cfg.leftIsA -eq $false) { $tmp = $left; $left = $right; $right = $tmp }
        if ($needA) { Start-Kiosk $chrome 'a' $Cfg.urlA $left }
        if ($needB) { Start-Kiosk $chrome 'b' $Cfg.urlB $right }
        Start-Sleep -Seconds 8
        # park the mouse pointer in the far bottom-right corner
        $maxX = ($screens | ForEach-Object { $_.Bounds.Right } | Measure-Object -Maximum).Maximum
        $maxY = ($screens | ForEach-Object { $_.Bounds.Bottom } | Measure-Object -Maximum).Maximum
        [SigWin]::SetCursorPos($maxX - 1, $maxY - 1) | Out-Null
    }
    Set-State 'on'
} elseif ($screenOff) {
    $running = (@(Get-KioskProcs 'a').Count -gt 0) -or (@(Get-KioskProcs 'b').Count -gt 0)
    if ($running) {
        Stop-Kiosk 'a'
        Stop-Kiosk 'b'
        Write-Log 'stopped kiosk windows (outside opening hours)'
    }
    if ((Get-State) -ne 'off') {
        Start-Sleep -Seconds 2
        # turn the monitors off (SC_MONITORPOWER = 2)
        [SigWin]::SendMessage([IntPtr]0xFFFF, 0x0112, [IntPtr]0xF170, [IntPtr]2) | Out-Null
        Set-State 'off'
        Write-Log 'displays turned off'
    }
} else {
    # outside opening hours, safe mode: keep monitors on, show plain black pages
    $screens = Get-Screens
    if ($screens.Count -lt 2) { Write-Log 'less than 2 screens (black mode)'; exit 0 }
    $chrome = Find-Chrome
    if (-not $chrome) { Write-Log 'chrome.exe not found'; exit 1 }
    $left = $screens[0]
    $right = $screens[$screens.Count - 1]
    if ($Cfg.leftIsA -eq $false) { $tmp = $left; $left = $right; $right = $tmp }
    if ((Get-State) -ne 'black') {
        Stop-Kiosk 'a'
        Stop-Kiosk 'b'
        Start-Sleep -Seconds 2
        Start-Kiosk $chrome 'a' $BlackUrl $left
        Start-Kiosk $chrome 'b' $BlackUrl $right
        Set-State 'black'
        Write-Log 'black mode started'
    } else {
        if (@(Get-KioskProcs 'a').Count -eq 0) { Start-Kiosk $chrome 'a' $BlackUrl $left }
        if (@(Get-KioskProcs 'b').Count -eq 0) { Start-Kiosk $chrome 'b' $BlackUrl $right }
    }
}

$dir = $PSScriptRoot
$uriLines = @(
    'param([string]$Uri)'
    '$dir = Split-Path $PSScriptRoot -Parent'
    'if ($Uri -match "sched-on") {'
    '    $act = New-ScheduledTaskAction -Execute "wscript.exe" -Argument "`"$dir\ext\run_hidden.vbs`""'
    '    $trg = New-ScheduledTaskTrigger -Daily -At 8:00AM'
    '    Register-ScheduledTask -TaskName "SteamDealsRadarMorning" -Action $act -Trigger $trg -Force | Out-Null'
    '} elseif ($Uri -match "sched-off") {'
    '    Unregister-ScheduledTask -TaskName "SteamDealsRadarMorning" -Confirm:$false -ErrorAction SilentlyContinue'
    '} else { & "$dir\Get-SteamDeals.ps1" -NoOpen }'
)
$uriLines | Set-Content "$dir\ext\handle_uri.ps1" -Encoding UTF8

$vbs = "Set sh = CreateObject(`"WScript.Shell`")`r`narg = `"`"`r`nIf WScript.Arguments.Count > 0 Then arg = WScript.Arguments(0)`r`nsh.Run `"powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"`"$dir\ext\handle_uri.ps1`"`" `"`"`" & arg & `"`"`"`", 0, True"
$vbs | Set-Content "$dir\ext\run_hidden.vbs" -Encoding ASCII

$reg = "HKCU:\Software\Classes\steamdeals"
New-Item -Path "$reg\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path $reg -Name "(Default)" -Value "URL:Steam Deals Radar"
Set-ItemProperty -Path $reg -Name "URL Protocol" -Value ""
Set-ItemProperty -Path $reg\shell\open\command -Name "(Default)" -Value "wscript.exe `"$dir\ext\run_hidden.vbs`" `"%1`""

$url = "file:///" + ($dir -replace '\\','/') + "/steam_deals.html"
"chrome.action.onClicked.addListener(async () => { const tabs = await chrome.tabs.query({ url: '$url*' }); if (tabs.length) { await chrome.tabs.update(tabs[0].id, { active: true }); chrome.tabs.reload(tabs[0].id); } else { chrome.tabs.create({ url: '$url' }); } });" | Set-Content "$dir\ext\background.js" -Encoding UTF8
Write-Host "Configured protocol + scheduler toggle!" -ForegroundColor Green

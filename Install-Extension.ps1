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
    '} elseif ($Uri -match "set-wish/(\d+)/(\d+)") {'
    '    "{\"steamId\":\"$($matches[1])\",\"minDiscount\":$($matches[2])}" | Set-Content "$dir\wishlist.json" -Encoding UTF8'
    '    & "$dir\Get-SteamDeals.ps1" -NoOpen'
    '} else { & "$dir\Get-SteamDeals.ps1" -NoOpen }'
)
$uriLines | Set-Content "$dir\ext\handle_uri.ps1" -Encoding UTF8

$url = "file:///" + ($dir -replace '\\','/') + "/steam_deals.html"
$sUrl = "https://store." + "steampowered" + ".com"
$cUrl = "https://steamcommunity" + ".com"
$bgLines = @(
    'chrome.action.onClicked.addListener(async () => {'
    "  const c = await chrome.cookies.get({ url: '$sUrl', name: 'steamLoginSecure' }) || await chrome.cookies.get({ url: '$cUrl', name: 'steamLoginSecure' });"
    '  const m = c && decodeURIComponent(c.value).match(/^(\d{17})/);'
    '  const sid = m ? m[1] : "";'
    "  const target = sid ? '$url?sid=' + sid : '$url';"
    "  const tabs = await chrome.tabs.query({ url: '$url*' });"
    '  if (tabs.length) { await chrome.tabs.update(tabs[0].id, { active: true, url: target }); }'
    '  else { chrome.tabs.create({ url: target }); }'
    '});'
)
$bgLines | Set-Content "$dir\ext\background.js" -Encoding UTF8
Write-Host "Auto-detect extension & URI handler ready!" -ForegroundColor Green

$dir = $PSScriptRoot
@"
Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""$dir\Get-SteamDeals.ps1"" -NoOpen", 0, True
"@ | Set-Content "$dir\ext\run_hidden.vbs" -Encoding ASCII

$reg = "HKCU:\Software\Classes\steamdeals"
New-Item -Path "$reg\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path $reg -Name "(Default)" -Value "URL:Steam Deals Radar"
Set-ItemProperty -Path $reg -Name "URL Protocol" -Value ""
Set-ItemProperty -Path $reg\shell\open\command -Name "(Default)" -Value "wscript.exe `"$dir\ext\run_hidden.vbs`""

$url = "file:///" + ($dir -replace '\\','/') + "/steam_deals.html"
"chrome.action.onClicked.addListener(async () => { const tabs = await chrome.tabs.query({ url: '$url*' }); if (tabs.length) { await chrome.tabs.update(tabs[0].id, { active: true }); chrome.tabs.reload(tabs[0].id); } else { chrome.tabs.create({ url: '$url' }); } });" | Set-Content "$dir\ext\background.js" -Encoding UTF8
Write-Host "Configured! Load unpacked from: $dir\ext" -ForegroundColor Green

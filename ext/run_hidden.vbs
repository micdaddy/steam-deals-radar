Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""E:\steam-deals-radar\Get-SteamDeals.ps1"" -NoOpen", 0, True

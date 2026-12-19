# Steam Deals Radar

A zero-dependency PowerShell Steam deal scanner and 1-click Chrome / Brave browser extension that finds **50%+ off** Steam games, filters out shovelware using Steam review scores, and tracks your Steam Wishlist with desktop alerts.

## Quick Setup
1. **Generate Initial Deals:** Run `.\Get-SteamDeals.ps1` in PowerShell to scan Steam specials (`Popular`, `Top Reviewed`, and `Lowest Price`) and build the dashboard.
2. **Configure Extension & Background Protocol:** Run `.\Install-Extension.ps1` to register the local `steamdeals://` URI handler (`wscript.exe` -> `ext\run_hidden.vbs`) and wire up the extension files.
3. **Load in Chrome or Brave:** Open `chrome://extensions` or `brave://extensions`, toggle **Developer mode** ON, click **Load unpacked**, and select the `ext` folder.

## First-Run Browser Prompt (Expected)
The first time you auto-sync your SteamID, click **↻ Refresh Live**, or toggle **⏰ 8AM Auto: ON/OFF**, Brave will display a confirmation dialog:
> *"Open Microsoft ® Windows Based Script Host?"*

This is safe and expected—it is the extension invoking `wscript.exe` locally to run `Get-SteamDeals.ps1` or update your Windows Scheduled Task silently in the background. Check **"Always allow..."** and click **Open Microsoft ® Windows Based Script Host** so it runs seamlessly on future clicks.

## Wishlist & Auto-Refresh
* **Auto-Detect SteamID:** Sign into Steam in Brave, then click the **Steam Deals Radar** toolbar icon—it reads your local `steamLoginSecure` cookie to auto-fill your 17-digit SteamID64 (ensure your Steam Profile **Game details** are set to **Public**).
* **In-GUI Controls:** Filter by review tier, price ceiling (`Under $20`, `$10`, `$5`), discount `%`, or `★ Wishlist Only`, and toggle the daily **8:00 AM** background scan directly from the top bar.


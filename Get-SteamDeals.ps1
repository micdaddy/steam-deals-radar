param([switch]$NoOpen)
$repo = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root "steam-deals-radar" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($repo -and $PWD.Path -ne $repo) { Set-Location $repo }
$base = "https://store." + "steampowered" + ".com"; $hdr = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
$cfg = if (Test-Path "wishlist.json") { Get-Content "wishlist.json" -Raw | ConvertFrom-Json } else { [PSCustomObject]@{ steamId=""; minDiscount=50; wishIds=@() } }
$wishIds = [System.Collections.Generic.HashSet[string]]::new()
foreach ($w in $cfg.wishIds) { if ($w) { [void]$wishIds.Add("$w") } }
if ($cfg.steamId) {
    try {
        $wl = Invoke-RestMethod ("https://api." + "steampowered" + ".com/IWishlistService/GetWishlist/v1/?steamid=$($cfg.steamId)") -Headers $hdr
        foreach ($item in $wl.response.items) { if ($item.appid) { [void]$wishIds.Add("$($item.appid)") } }
    } catch {}
}
$deals = [System.Collections.Generic.List[object]]::new()
$queries = @(
    "sort_by=&specials=1", "sort_by=Reviews_DESC&specials=1", "sort_by=Price_ASC&specials=1",
    "sort_by=Released_DESC&specials=1", "sort_by=Name_ASC&specials=1", "sort_by=Name_DESC&specials=1",
    "sort_by=Reviews_DESC&specials=1&maxprice=5", "sort_by=Reviews_DESC&specials=1&maxprice=10",
    "sort_by=Reviews_DESC&specials=1&maxprice=20", "sort_by=Reviews_DESC&specials=1&maxprice=40"
)
foreach ($q in $queries) {
    for ($start = 0; $start -lt 1000; $start += 50) {
        try { $r = Invoke-RestMethod "$base/search/results/?query&start=$start&count=100&category1=998&$q&cc=us&l=english&infinite=1" -Headers $hdr } catch { break }
        if (-not $r.results_html -or $r.results_html.Length -lt 200) { break }
        foreach ($row in ($r.results_html -split 'data-ds-appid="')) {
            if ($row -match '^(\d+)"' -and $row -match '-(\d+)%') {
                $id = $matches[1]; $d = [int]([regex]::Match($row, '-(\d+)%').Groups[1].Value)
                if ($d -lt 5 -and -not $wishIds.Contains($id)) { continue }
                $title = if ($row -match 'class="title"[^>]*>(.*?)</span>') { $matches[1] -replace '<.*?>','' } else { "App $id" }
                $rawImg = if ($row -match '<img[^>]+src="([^"]+)"') { $matches[1] } else { "" }
                $prices = [regex]::Matches($row, '\$(\d+\.\d{2})')
                $orig = if ($prices.Count -ge 1) { [double]$prices[0].Groups[1].Value } else { 0 }
                $sale = if ($prices.Count -ge 2) { [double]$prices[1].Groups[1].Value } else { $orig }
                $rev = if ($row -match 'search_review_summary\s+(positive|mixed|negative)') { $matches[1] } else { 'positive' }
                $tier = if ($rev -eq 'positive' -and $orig -ge 24.99) { 'top' } elseif ($rev -eq 'positive') { 'indie' } else { 'other' }
                $deals.Add([PSCustomObject]@{ id=$id; name=$title; disc=$d; orig=$orig; sale=$sale; tier=$tier; wish=$wishIds.Contains($id); img=($rawImg -replace 'capsule_sm_120','header'); fallback=$rawImg; url="$base/app/$id/" })
            }
        }
        Start-Sleep -Milliseconds 900
    }
}
foreach ($wid in $wishIds) {
    if (-not ($deals | Where-Object { $_.id -eq $wid })) {
        try {
            $d = (Invoke-RestMethod "$base/api/appdetails?appids=$wid&cc=us&filters=basic,price_overview" -Headers $hdr).$wid.data
            if ($d) {
                $p = $d.price_overview
                $n = if ($d.name) { $d.name } else { "App $wid" }
                $disc = if ($p) { [int]$p.discount_percent } else { 0 }
                $orig = if ($p) { [math]::Round($p.initial/100,2) } else { 0 }
                $sale = if ($p) { [math]::Round($p.final/100,2) } else { 0 }
                $img = if ($d.header_image) { $d.header_image } else { "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$wid/header.jpg" }
                $deals.Add([PSCustomObject]@{ id=$wid; name=$n; disc=$disc; orig=$orig; sale=$sale; tier='top'; wish=$true; img=$img; fallback=$img; url="$base/app/$wid/" })
            }
        } catch {}
    }
}
$arr = @($deals | Group-Object id | ForEach-Object { $_.Group[0] } | Sort-Object @{E={$_.wish};Descending=$true}, @{E={$_.disc};Descending=$true})
Write-Host "Loaded $($arr.Count) unique deals ($($wishIds.Count) wishlist IDs tracked)!" -ForegroundColor Green
$schedOn = [bool](Get-ScheduledTask -TaskName "SteamDealsRadarMorning" -ErrorAction SilentlyContinue)
$json = if ($arr.Count -eq 1) { "[$($arr | ConvertTo-Json -Compress)]" } elseif (-not $arr) { "[]" } else { $arr | ConvertTo-Json -Compress }
$outFile = Join-Path $PWD.Path "ext\steam_deals.html"; $jsFile = Join-Path $PWD.Path "ext\deals_app.js"
@"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Steam Deals</title><link rel="icon" href="steam.ico"><style>
body{background:#1b2838;color:#c7d5e0;font-family:Arial,sans-serif;margin:0;padding:20px}
.top{max-width:1060px;margin:auto;display:flex;gap:8px;align-items:center;background:#171a21;padding:14px;border-radius:4px;flex-wrap:wrap}
h1{margin:0 auto 0 0;color:#fff;font-size:19px} input,select,button{background:#2a475e;color:#fff;border:1px solid #000;padding:8px;border-radius:3px}
button{background:#4c6b22;color:#beee11;font-weight:bold;cursor:pointer} button:hover{background:#5c802a} .off{background:#3d4450;color:#9fb2c3}
.list{max-width:1060px;margin:14px auto;display:flex;flex-direction:column;gap:8px}
.row{display:flex;align-items:center;background:#16202d;text-decoration:none;color:inherit;transition:.15s}.row:hover{background:#2a475e}
.row.w{border-left:4px solid #f5c518;background:#222c38} .wtag{background:#f5c518;color:#111;font-size:11px;font-weight:bold;padding:2px 6px;border-radius:3px;margin-left:8px}
.row img{width:184px;height:69px;object-fit:cover;background:#0e141b}.title{flex:1;padding:0 15px;font-size:15px;color:#fff}
.badge{background:#4c6b22;color:#beee11;font-weight:bold;font-size:18px;padding:10px 14px}
.prices{background:#00000044;padding:6px 14px;text-align:right;min-width:78px}.orig{text-decoration:line-through;color:#738895;font-size:11px}.sale{color:#beee11;font-size:15px;font-weight:bold}
</style></head><body><div class="top"><h1>STEAM DEALS (<span id="cnt">0</span>)</h1><input id="q" placeholder="Filter titles...">
<select id="tier"><option value="good" selected>All Quality (Positive)</option><option value="wish">★ Wishlist Only</option><option value="top">Top Titles ($25+ Base)</option><option value="indie">Indie & Budget Gems</option><option value="all">Include Mixed/Unrated</option></select>
<select id="maxp"><option value="9999" selected>Any Price</option><option value="20">Under $20</option><option value="10">Under $10</option><option value="5">Under $5</option></select>
<select id="min"><option value="5" selected>Any Discount (5%+)</option><option value="25">25%+ Off</option><option value="50">50%+ Off</option><option value="70">70%+ Off</option><option value="80">80%+ Off</option><option value="90">90%+ Off</option></select>
<select id="s"><option value="disc">Highest Discount %</option><option value="sale">Lowest Price</option><option value="name">Name A-Z</option></select>
<input id="sid" placeholder="17-digit SteamID64" value="$($cfg.steamId)" style="width:145px"><input id="wpct" type="number" value="$($cfg.minDiscount)" style="width:52px" title="Alert %"><button id="savew">★ Save</button>
<button id="sch" class="$(if($schedOn){''}else{'off'})">$(if($schedOn){'⏰ 8AM Auto: ON'}else{'⏰ 8AM Auto: OFF'})</button>
<button id="ref">↻ Refresh Live</button>
</div><div id="list" class="list"></div><iframe id="trig" style="display:none"></iframe><script src="deals_app.js"></script></body></html>
"@ | Set-Content -Path $outFile -Encoding UTF8

@"
const D=$json; let schOn=$($schedOn.ToString().ToLower());
const `$=id=>document.getElementById(id);
function saveWish(){const s=`$('sid').value.trim(),p=`$('wpct').value||50;if(!/^\d{17}`$/.test(s))return alert('Enter 17-digit SteamID64');`$('trig').src='steamdeals://set-wish/'+s+'/'+p;setTimeout(()=>location.href=location.pathname,9000);}
function toggleSched(){schOn=!schOn;const b=`$('sch');b.textContent=schOn?'⏰ 8AM Auto: ON':'⏰ 8AM Auto: OFF';b.className=schOn?'':'off';`$('trig').src=schOn?'steamdeals://sched-on':'steamdeals://sched-off';}
function refreshLive(){const b=`$('ref');b.disabled=true;b.textContent='Scanning...';`$('trig').src='steamdeals://refresh';setTimeout(()=>location.reload(),9000);}
function render(){const q=`$('q').value.toLowerCase(),t=`$('tier').value,mp=+`$('maxp').value,m=+`$('min').value,s=`$('s').value;
const f=D.filter(x=>(x.wish||x.disc>=m)&&x.sale<=mp&&x.name.toLowerCase().includes(q)&&(t==='all'||(t==='wish'&&x.wish)||(t==='good'&&x.tier!=='other')||x.tier===t)).sort((a,b)=>(b.wish-a.wish)||(s==='name'?a.name.localeCompare(b.name):s==='sale'?a.sale-b.sale:b.disc-a.disc));
`$('cnt').textContent=f.length;
`$('list').innerHTML=f.map(x=>'<a class="row'+(x.wish?' w':'')+'" href="'+x.url+'" target="_blank"><img src="'+x.img+'"><div class="title">'+x.name+(x.wish?'<span class="wtag">★ WISHLIST</span>':'')+'</div><div class="badge">-'+x.disc+'%</div><div class="prices"><div class="orig">$'+x.orig.toFixed(2)+'</div><div class="sale">$'+x.sale.toFixed(2)+'</div></div></a>').join('');}
['q','tier','maxp','min','s'].forEach(k=>`$(k).addEventListener(k==='q'?'input':'change',render));
`$('savew').onclick=saveWish; `$('sch').onclick=toggleSched; `$('ref').onclick=refreshLive;
const usp=new URLSearchParams(location.search),qs=usp.get('sid'),qw=usp.get('wids');if(qw){`$('trig').src='steamdeals://sync-wish/'+qw;setTimeout(()=>location.href=location.pathname,12000);}if(qs&&!`$('sid').value){`$('sid').value=qs;saveWish();}
(async()=>{try{const r=await fetch('https://store.steampowered.com/dynamicstore/userdata/',{credentials:'include'});const j=await r.json();const ids=(j.rgWishlist||[]).map(String);if(!ids.length)return;localStorage.setItem('wishIds',JSON.stringify(ids));const have=new Set(D.map(x=>String(x.id)));D.forEach(x=>{if(ids.includes(String(x.id)))x.wish=true;});render();const miss=ids.filter(id=>!have.has(id));for(let i=0;i<miss.length;i+=40){const b=miss.slice(i,i+40).join(',');const d=await(await fetch('https://store.steampowered.com/api/appdetails?appids='+b+'&cc=us&filters=price_overview')).json();for(const id of Object.keys(d)){const info=d[id]&&d[id].data;if(info&&info.price_overview&&info.price_overview.discount_percent>0){const p=info.price_overview;D.push({id:id,name:(info.name||'App '+id),disc:p.discount_percent,orig:p.initial/100,sale:p.final/100,tier:'top',wish:true,img:(info.header_image||'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/header.jpg'),fallback:'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/capsule_184x69.jpg',url:'https://store.steampowered.com/app/'+id+'/'});}}render();}}catch(e){}})();
render();
"@ | Set-Content -Path $jsFile -Encoding UTF8
Get-PSDrive -PSProvider FileSystem | Where-Object { param([switch]$NoOpen)
$repo = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root "steam-deals-radar" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($repo -and $PWD.Path -ne $repo) { Set-Location $repo }
$base = "https://store." + "steampowered" + ".com"; $hdr = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
$cfg = if (Test-Path "wishlist.json") { Get-Content "wishlist.json" -Raw | ConvertFrom-Json } else { [PSCustomObject]@{ steamId=""; minDiscount=50; wishIds=@() } }
$wishIds = [System.Collections.Generic.HashSet[string]]::new()
foreach ($w in $cfg.wishIds) { if ($w) { [void]$wishIds.Add("$w") } }
if ($cfg.steamId) {
    try {
        $wl = Invoke-RestMethod ("https://api." + "steampowered" + ".com/IWishlistService/GetWishlist/v1/?steamid=$($cfg.steamId)") -Headers $hdr
        foreach ($item in $wl.response.items) { if ($item.appid) { [void]$wishIds.Add("$($item.appid)") } }
    } catch {}
}
$deals = [System.Collections.Generic.List[object]]::new()
$queries = @(
    "sort_by=&specials=1", "sort_by=Reviews_DESC&specials=1", "sort_by=Price_ASC&specials=1",
    "sort_by=Released_DESC&specials=1", "sort_by=Name_ASC&specials=1", "sort_by=Name_DESC&specials=1",
    "sort_by=Reviews_DESC&specials=1&maxprice=5", "sort_by=Reviews_DESC&specials=1&maxprice=10",
    "sort_by=Reviews_DESC&specials=1&maxprice=20", "sort_by=Reviews_DESC&specials=1&maxprice=40"
)
foreach ($q in $queries) {
    for ($start = 0; $start -lt 1000; $start += 50) {
        try { $r = Invoke-RestMethod "$base/search/results/?query&start=$start&count=100&category1=998&$q&cc=us&l=english&infinite=1" -Headers $hdr } catch { break }
        if (-not $r.results_html -or $r.results_html.Length -lt 200) { break }
        foreach ($row in ($r.results_html -split 'data-ds-appid="')) {
            if ($row -match '^(\d+)"' -and $row -match '-(\d+)%') {
                $id = $matches[1]; $d = [int]([regex]::Match($row, '-(\d+)%').Groups[1].Value)
                if ($d -lt 5 -and -not $wishIds.Contains($id)) { continue }
                $title = if ($row -match 'class="title"[^>]*>(.*?)</span>') { $matches[1] -replace '<.*?>','' } else { "App $id" }
                $rawImg = if ($row -match '<img[^>]+src="([^"]+)"') { $matches[1] } else { "" }
                $prices = [regex]::Matches($row, '\$(\d+\.\d{2})')
                $orig = if ($prices.Count -ge 1) { [double]$prices[0].Groups[1].Value } else { 0 }
                $sale = if ($prices.Count -ge 2) { [double]$prices[1].Groups[1].Value } else { $orig }
                $rev = if ($row -match 'search_review_summary\s+(positive|mixed|negative)') { $matches[1] } else { 'positive' }
                $tier = if ($rev -eq 'positive' -and $orig -ge 24.99) { 'top' } elseif ($rev -eq 'positive') { 'indie' } else { 'other' }
                $deals.Add([PSCustomObject]@{ id=$id; name=$title; disc=$d; orig=$orig; sale=$sale; tier=$tier; wish=$wishIds.Contains($id); img=($rawImg -replace 'capsule_sm_120','header'); fallback=$rawImg; url="$base/app/$id/" })
            }
        }
        Start-Sleep -Milliseconds 900
    }
}
foreach ($wid in $wishIds) {
    if (-not ($deals | Where-Object { $_.id -eq $wid })) {
        try {
            $d = (Invoke-RestMethod "$base/api/appdetails?appids=$wid&cc=us&filters=basic,price_overview" -Headers $hdr).$wid.data
            if ($d) {
                $p = $d.price_overview
                $n = if ($d.name) { $d.name } else { "App $wid" }
                $disc = if ($p) { [int]$p.discount_percent } else { 0 }
                $orig = if ($p) { [math]::Round($p.initial/100,2) } else { 0 }
                $sale = if ($p) { [math]::Round($p.final/100,2) } else { 0 }
                $img = if ($d.header_image) { $d.header_image } else { "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$wid/header.jpg" }
                $deals.Add([PSCustomObject]@{ id=$wid; name=$n; disc=$disc; orig=$orig; sale=$sale; tier='top'; wish=$true; img=$img; fallback=$img; url="$base/app/$wid/" })
            }
        } catch {}
    }
}
$arr = @($deals | Group-Object id | ForEach-Object { $_.Group[0] } | Sort-Object @{E={$_.wish};Descending=$true}, @{E={$_.disc};Descending=$true})
Write-Host "Loaded $($arr.Count) unique deals ($($wishIds.Count) wishlist IDs tracked)!" -ForegroundColor Green
$schedOn = [bool](Get-ScheduledTask -TaskName "SteamDealsRadarMorning" -ErrorAction SilentlyContinue)
$json = if ($arr.Count -eq 1) { "[$($arr | ConvertTo-Json -Compress)]" } elseif (-not $arr) { "[]" } else { $arr | ConvertTo-Json -Compress }
$outFile = Join-Path $PWD.Path "ext\steam_deals.html"; $jsFile = Join-Path $PWD.Path "ext\deals_app.js"
@"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Steam Deals</title><link rel="icon" href="steam.ico"><style>
body{background:#1b2838;color:#c7d5e0;font-family:Arial,sans-serif;margin:0;padding:20px}
.top{max-width:1060px;margin:auto;display:flex;gap:8px;align-items:center;background:#171a21;padding:14px;border-radius:4px;flex-wrap:wrap}
h1{margin:0 auto 0 0;color:#fff;font-size:19px} input,select,button{background:#2a475e;color:#fff;border:1px solid #000;padding:8px;border-radius:3px}
button{background:#4c6b22;color:#beee11;font-weight:bold;cursor:pointer} button:hover{background:#5c802a} .off{background:#3d4450;color:#9fb2c3}
.list{max-width:1060px;margin:14px auto;display:flex;flex-direction:column;gap:8px}
.row{display:flex;align-items:center;background:#16202d;text-decoration:none;color:inherit;transition:.15s}.row:hover{background:#2a475e}
.row.w{border-left:4px solid #f5c518;background:#222c38} .wtag{background:#f5c518;color:#111;font-size:11px;font-weight:bold;padding:2px 6px;border-radius:3px;margin-left:8px}
.row img{width:184px;height:69px;object-fit:cover;background:#0e141b}.title{flex:1;padding:0 15px;font-size:15px;color:#fff}
.badge{background:#4c6b22;color:#beee11;font-weight:bold;font-size:18px;padding:10px 14px}
.prices{background:#00000044;padding:6px 14px;text-align:right;min-width:78px}.orig{text-decoration:line-through;color:#738895;font-size:11px}.sale{color:#beee11;font-size:15px;font-weight:bold}
</style></head><body><div class="top"><h1>STEAM DEALS (<span id="cnt">0</span>)</h1><input id="q" placeholder="Filter titles...">
<select id="tier"><option value="good" selected>All Quality (Positive)</option><option value="wish">★ Wishlist Only</option><option value="top">Top Titles ($25+ Base)</option><option value="indie">Indie & Budget Gems</option><option value="all">Include Mixed/Unrated</option></select>
<select id="maxp"><option value="9999" selected>Any Price</option><option value="20">Under $20</option><option value="10">Under $10</option><option value="5">Under $5</option></select>
<select id="min"><option value="5" selected>Any Discount (5%+)</option><option value="25">25%+ Off</option><option value="50">50%+ Off</option><option value="70">70%+ Off</option><option value="80">80%+ Off</option><option value="90">90%+ Off</option></select>
<select id="s"><option value="disc">Highest Discount %</option><option value="sale">Lowest Price</option><option value="name">Name A-Z</option></select>
<input id="sid" placeholder="17-digit SteamID64" value="$($cfg.steamId)" style="width:145px"><input id="wpct" type="number" value="$($cfg.minDiscount)" style="width:52px" title="Alert %"><button id="savew">★ Save</button>
<button id="sch" class="$(if($schedOn){''}else{'off'})">$(if($schedOn){'⏰ 8AM Auto: ON'}else{'⏰ 8AM Auto: OFF'})</button>
<button id="ref">↻ Refresh Live</button>
</div><div id="list" class="list"></div><iframe id="trig" style="display:none"></iframe><script src="deals_app.js"></script></body></html>
"@ | Set-Content -Path $outFile -Encoding UTF8

@"
const D=$json; let schOn=$($schedOn.ToString().ToLower());
const `$=id=>document.getElementById(id);
function saveWish(){const s=`$('sid').value.trim(),p=`$('wpct').value||50;if(!/^\d{17}`$/.test(s))return alert('Enter 17-digit SteamID64');`$('trig').src='steamdeals://set-wish/'+s+'/'+p;setTimeout(()=>location.href=location.pathname,9000);}
function toggleSched(){schOn=!schOn;const b=`$('sch');b.textContent=schOn?'⏰ 8AM Auto: ON':'⏰ 8AM Auto: OFF';b.className=schOn?'':'off';`$('trig').src=schOn?'steamdeals://sched-on':'steamdeals://sched-off';}
function refreshLive(){const b=`$('ref');b.disabled=true;b.textContent='Scanning...';`$('trig').src='steamdeals://refresh';setTimeout(()=>location.reload(),9000);}
function render(){const q=`$('q').value.toLowerCase(),t=`$('tier').value,mp=+`$('maxp').value,m=+`$('min').value,s=`$('s').value;
const f=D.filter(x=>(x.wish||x.disc>=m)&&x.sale<=mp&&x.name.toLowerCase().includes(q)&&(t==='all'||(t==='wish'&&x.wish)||(t==='good'&&x.tier!=='other')||x.tier===t)).sort((a,b)=>(b.wish-a.wish)||(s==='name'?a.name.localeCompare(b.name):s==='sale'?a.sale-b.sale:b.disc-a.disc));
`$('cnt').textContent=f.length;
`$('list').innerHTML=f.map(x=>'<a class="row'+(x.wish?' w':'')+'" href="'+x.url+'" target="_blank"><img src="'+x.img+'"><div class="title">'+x.name+(x.wish?'<span class="wtag">★ WISHLIST</span>':'')+'</div><div class="badge">-'+x.disc+'%</div><div class="prices"><div class="orig">$'+x.orig.toFixed(2)+'</div><div class="sale">$'+x.sale.toFixed(2)+'</div></div></a>').join('');}
['q','tier','maxp','min','s'].forEach(k=>`$(k).addEventListener(k==='q'?'input':'change',render));
`$('savew').onclick=saveWish; `$('sch').onclick=toggleSched; `$('ref').onclick=refreshLive;
const usp=new URLSearchParams(location.search),qs=usp.get('sid'),qw=usp.get('wids');if(qw){`$('trig').src='steamdeals://sync-wish/'+qw;setTimeout(()=>location.href=location.pathname,12000);}if(qs&&!`$('sid').value){`$('sid').value=qs;saveWish();}
(async()=>{try{const r=await fetch('https://store.steampowered.com/dynamicstore/userdata/',{credentials:'include'});const j=await r.json();const ids=(j.rgWishlist||[]).map(String);if(!ids.length)return;localStorage.setItem('wishIds',JSON.stringify(ids));const have=new Set(D.map(x=>String(x.id)));D.forEach(x=>{if(ids.includes(String(x.id)))x.wish=true;});render();const miss=ids.filter(id=>!have.has(id));for(let i=0;i<miss.length;i+=40){const b=miss.slice(i,i+40).join(',');const d=await(await fetch('https://store.steampowered.com/api/appdetails?appids='+b+'&cc=us&filters=price_overview')).json();for(const id of Object.keys(d)){const info=d[id]&&d[id].data;if(info&&info.price_overview&&info.price_overview.discount_percent>0){const p=info.price_overview;D.push({id:id,name:(info.name||'App '+id),disc:p.discount_percent,orig:p.initial/100,sale:p.final/100,tier:'top',wish:true,img:(info.header_image||'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/header.jpg'),fallback:'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/capsule_184x69.jpg',url:'https://store.steampowered.com/app/'+id+'/'});}}render();}}catch(e){}})();
render();
"@ | Set-Content -Path $jsFile -Encoding UTF8

$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe","$env:ProgramFiles\Google\Chrome\Application\chrome.exe","${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe","$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $NoOpen -and $brave) { Start-Process $brave $outFile }










.Root -match '^[C-Z]:\\

$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe","$env:ProgramFiles\Google\Chrome\Application\chrome.exe","${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe","$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $NoOpen -and $brave) { Start-Process $brave $outFile }










 } | ForEach-Object {
    $d = if (param([switch]$NoOpen)
$repo = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root "steam-deals-radar" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($repo -and $PWD.Path -ne $repo) { Set-Location $repo }
$base = "https://store." + "steampowered" + ".com"; $hdr = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
$cfg = if (Test-Path "wishlist.json") { Get-Content "wishlist.json" -Raw | ConvertFrom-Json } else { [PSCustomObject]@{ steamId=""; minDiscount=50; wishIds=@() } }
$wishIds = [System.Collections.Generic.HashSet[string]]::new()
foreach ($w in $cfg.wishIds) { if ($w) { [void]$wishIds.Add("$w") } }
if ($cfg.steamId) {
    try {
        $wl = Invoke-RestMethod ("https://api." + "steampowered" + ".com/IWishlistService/GetWishlist/v1/?steamid=$($cfg.steamId)") -Headers $hdr
        foreach ($item in $wl.response.items) { if ($item.appid) { [void]$wishIds.Add("$($item.appid)") } }
    } catch {}
}
$deals = [System.Collections.Generic.List[object]]::new()
$queries = @(
    "sort_by=&specials=1", "sort_by=Reviews_DESC&specials=1", "sort_by=Price_ASC&specials=1",
    "sort_by=Released_DESC&specials=1", "sort_by=Name_ASC&specials=1", "sort_by=Name_DESC&specials=1",
    "sort_by=Reviews_DESC&specials=1&maxprice=5", "sort_by=Reviews_DESC&specials=1&maxprice=10",
    "sort_by=Reviews_DESC&specials=1&maxprice=20", "sort_by=Reviews_DESC&specials=1&maxprice=40"
)
foreach ($q in $queries) {
    for ($start = 0; $start -lt 1000; $start += 50) {
        try { $r = Invoke-RestMethod "$base/search/results/?query&start=$start&count=100&category1=998&$q&cc=us&l=english&infinite=1" -Headers $hdr } catch { break }
        if (-not $r.results_html -or $r.results_html.Length -lt 200) { break }
        foreach ($row in ($r.results_html -split 'data-ds-appid="')) {
            if ($row -match '^(\d+)"' -and $row -match '-(\d+)%') {
                $id = $matches[1]; $d = [int]([regex]::Match($row, '-(\d+)%').Groups[1].Value)
                if ($d -lt 5 -and -not $wishIds.Contains($id)) { continue }
                $title = if ($row -match 'class="title"[^>]*>(.*?)</span>') { $matches[1] -replace '<.*?>','' } else { "App $id" }
                $rawImg = if ($row -match '<img[^>]+src="([^"]+)"') { $matches[1] } else { "" }
                $prices = [regex]::Matches($row, '\$(\d+\.\d{2})')
                $orig = if ($prices.Count -ge 1) { [double]$prices[0].Groups[1].Value } else { 0 }
                $sale = if ($prices.Count -ge 2) { [double]$prices[1].Groups[1].Value } else { $orig }
                $rev = if ($row -match 'search_review_summary\s+(positive|mixed|negative)') { $matches[1] } else { 'positive' }
                $tier = if ($rev -eq 'positive' -and $orig -ge 24.99) { 'top' } elseif ($rev -eq 'positive') { 'indie' } else { 'other' }
                $deals.Add([PSCustomObject]@{ id=$id; name=$title; disc=$d; orig=$orig; sale=$sale; tier=$tier; wish=$wishIds.Contains($id); img=($rawImg -replace 'capsule_sm_120','header'); fallback=$rawImg; url="$base/app/$id/" })
            }
        }
        Start-Sleep -Milliseconds 900
    }
}
foreach ($wid in $wishIds) {
    if (-not ($deals | Where-Object { $_.id -eq $wid })) {
        try {
            $d = (Invoke-RestMethod "$base/api/appdetails?appids=$wid&cc=us&filters=basic,price_overview" -Headers $hdr).$wid.data
            if ($d) {
                $p = $d.price_overview
                $n = if ($d.name) { $d.name } else { "App $wid" }
                $disc = if ($p) { [int]$p.discount_percent } else { 0 }
                $orig = if ($p) { [math]::Round($p.initial/100,2) } else { 0 }
                $sale = if ($p) { [math]::Round($p.final/100,2) } else { 0 }
                $img = if ($d.header_image) { $d.header_image } else { "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$wid/header.jpg" }
                $deals.Add([PSCustomObject]@{ id=$wid; name=$n; disc=$disc; orig=$orig; sale=$sale; tier='top'; wish=$true; img=$img; fallback=$img; url="$base/app/$wid/" })
            }
        } catch {}
    }
}
$arr = @($deals | Group-Object id | ForEach-Object { $_.Group[0] } | Sort-Object @{E={$_.wish};Descending=$true}, @{E={$_.disc};Descending=$true})
Write-Host "Loaded $($arr.Count) unique deals ($($wishIds.Count) wishlist IDs tracked)!" -ForegroundColor Green
$schedOn = [bool](Get-ScheduledTask -TaskName "SteamDealsRadarMorning" -ErrorAction SilentlyContinue)
$json = if ($arr.Count -eq 1) { "[$($arr | ConvertTo-Json -Compress)]" } elseif (-not $arr) { "[]" } else { $arr | ConvertTo-Json -Compress }
$outFile = Join-Path $PWD.Path "ext\steam_deals.html"; $jsFile = Join-Path $PWD.Path "ext\deals_app.js"
@"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Steam Deals</title><link rel="icon" href="steam.ico"><style>
body{background:#1b2838;color:#c7d5e0;font-family:Arial,sans-serif;margin:0;padding:20px}
.top{max-width:1060px;margin:auto;display:flex;gap:8px;align-items:center;background:#171a21;padding:14px;border-radius:4px;flex-wrap:wrap}
h1{margin:0 auto 0 0;color:#fff;font-size:19px} input,select,button{background:#2a475e;color:#fff;border:1px solid #000;padding:8px;border-radius:3px}
button{background:#4c6b22;color:#beee11;font-weight:bold;cursor:pointer} button:hover{background:#5c802a} .off{background:#3d4450;color:#9fb2c3}
.list{max-width:1060px;margin:14px auto;display:flex;flex-direction:column;gap:8px}
.row{display:flex;align-items:center;background:#16202d;text-decoration:none;color:inherit;transition:.15s}.row:hover{background:#2a475e}
.row.w{border-left:4px solid #f5c518;background:#222c38} .wtag{background:#f5c518;color:#111;font-size:11px;font-weight:bold;padding:2px 6px;border-radius:3px;margin-left:8px}
.row img{width:184px;height:69px;object-fit:cover;background:#0e141b}.title{flex:1;padding:0 15px;font-size:15px;color:#fff}
.badge{background:#4c6b22;color:#beee11;font-weight:bold;font-size:18px;padding:10px 14px}
.prices{background:#00000044;padding:6px 14px;text-align:right;min-width:78px}.orig{text-decoration:line-through;color:#738895;font-size:11px}.sale{color:#beee11;font-size:15px;font-weight:bold}
</style></head><body><div class="top"><h1>STEAM DEALS (<span id="cnt">0</span>)</h1><input id="q" placeholder="Filter titles...">
<select id="tier"><option value="good" selected>All Quality (Positive)</option><option value="wish">★ Wishlist Only</option><option value="top">Top Titles ($25+ Base)</option><option value="indie">Indie & Budget Gems</option><option value="all">Include Mixed/Unrated</option></select>
<select id="maxp"><option value="9999" selected>Any Price</option><option value="20">Under $20</option><option value="10">Under $10</option><option value="5">Under $5</option></select>
<select id="min"><option value="5" selected>Any Discount (5%+)</option><option value="25">25%+ Off</option><option value="50">50%+ Off</option><option value="70">70%+ Off</option><option value="80">80%+ Off</option><option value="90">90%+ Off</option></select>
<select id="s"><option value="disc">Highest Discount %</option><option value="sale">Lowest Price</option><option value="name">Name A-Z</option></select>
<input id="sid" placeholder="17-digit SteamID64" value="$($cfg.steamId)" style="width:145px"><input id="wpct" type="number" value="$($cfg.minDiscount)" style="width:52px" title="Alert %"><button id="savew">★ Save</button>
<button id="sch" class="$(if($schedOn){''}else{'off'})">$(if($schedOn){'⏰ 8AM Auto: ON'}else{'⏰ 8AM Auto: OFF'})</button>
<button id="ref">↻ Refresh Live</button>
</div><div id="list" class="list"></div><iframe id="trig" style="display:none"></iframe><script src="deals_app.js"></script></body></html>
"@ | Set-Content -Path $outFile -Encoding UTF8

@"
const D=$json; let schOn=$($schedOn.ToString().ToLower());
const `$=id=>document.getElementById(id);
function saveWish(){const s=`$('sid').value.trim(),p=`$('wpct').value||50;if(!/^\d{17}`$/.test(s))return alert('Enter 17-digit SteamID64');`$('trig').src='steamdeals://set-wish/'+s+'/'+p;setTimeout(()=>location.href=location.pathname,9000);}
function toggleSched(){schOn=!schOn;const b=`$('sch');b.textContent=schOn?'⏰ 8AM Auto: ON':'⏰ 8AM Auto: OFF';b.className=schOn?'':'off';`$('trig').src=schOn?'steamdeals://sched-on':'steamdeals://sched-off';}
function refreshLive(){const b=`$('ref');b.disabled=true;b.textContent='Scanning...';`$('trig').src='steamdeals://refresh';setTimeout(()=>location.reload(),9000);}
function render(){const q=`$('q').value.toLowerCase(),t=`$('tier').value,mp=+`$('maxp').value,m=+`$('min').value,s=`$('s').value;
const f=D.filter(x=>(x.wish||x.disc>=m)&&x.sale<=mp&&x.name.toLowerCase().includes(q)&&(t==='all'||(t==='wish'&&x.wish)||(t==='good'&&x.tier!=='other')||x.tier===t)).sort((a,b)=>(b.wish-a.wish)||(s==='name'?a.name.localeCompare(b.name):s==='sale'?a.sale-b.sale:b.disc-a.disc));
`$('cnt').textContent=f.length;
`$('list').innerHTML=f.map(x=>'<a class="row'+(x.wish?' w':'')+'" href="'+x.url+'" target="_blank"><img src="'+x.img+'"><div class="title">'+x.name+(x.wish?'<span class="wtag">★ WISHLIST</span>':'')+'</div><div class="badge">-'+x.disc+'%</div><div class="prices"><div class="orig">$'+x.orig.toFixed(2)+'</div><div class="sale">$'+x.sale.toFixed(2)+'</div></div></a>').join('');}
['q','tier','maxp','min','s'].forEach(k=>`$(k).addEventListener(k==='q'?'input':'change',render));
`$('savew').onclick=saveWish; `$('sch').onclick=toggleSched; `$('ref').onclick=refreshLive;
const usp=new URLSearchParams(location.search),qs=usp.get('sid'),qw=usp.get('wids');if(qw){`$('trig').src='steamdeals://sync-wish/'+qw;setTimeout(()=>location.href=location.pathname,12000);}if(qs&&!`$('sid').value){`$('sid').value=qs;saveWish();}
(async()=>{try{const r=await fetch('https://store.steampowered.com/dynamicstore/userdata/',{credentials:'include'});const j=await r.json();const ids=(j.rgWishlist||[]).map(String);if(!ids.length)return;localStorage.setItem('wishIds',JSON.stringify(ids));const have=new Set(D.map(x=>String(x.id)));D.forEach(x=>{if(ids.includes(String(x.id)))x.wish=true;});render();const miss=ids.filter(id=>!have.has(id));for(let i=0;i<miss.length;i+=40){const b=miss.slice(i,i+40).join(',');const d=await(await fetch('https://store.steampowered.com/api/appdetails?appids='+b+'&cc=us&filters=price_overview')).json();for(const id of Object.keys(d)){const info=d[id]&&d[id].data;if(info&&info.price_overview&&info.price_overview.discount_percent>0){const p=info.price_overview;D.push({id:id,name:(info.name||'App '+id),disc:p.discount_percent,orig:p.initial/100,sale:p.final/100,tier:'top',wish:true,img:(info.header_image||'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/header.jpg'),fallback:'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/capsule_184x69.jpg',url:'https://store.steampowered.com/app/'+id+'/'});}}render();}}catch(e){}})();
render();
"@ | Set-Content -Path $jsFile -Encoding UTF8

$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe","$env:ProgramFiles\Google\Chrome\Application\chrome.exe","${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe","$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $NoOpen -and $brave) { Start-Process $brave $outFile }










.Name -eq 'C') { "$env:USERPROFILE\brave-extensions\steam-deals-radar\ext" } else { "$(param([switch]$NoOpen)
$repo = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root "steam-deals-radar" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($repo -and $PWD.Path -ne $repo) { Set-Location $repo }
$base = "https://store." + "steampowered" + ".com"; $hdr = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
$cfg = if (Test-Path "wishlist.json") { Get-Content "wishlist.json" -Raw | ConvertFrom-Json } else { [PSCustomObject]@{ steamId=""; minDiscount=50; wishIds=@() } }
$wishIds = [System.Collections.Generic.HashSet[string]]::new()
foreach ($w in $cfg.wishIds) { if ($w) { [void]$wishIds.Add("$w") } }
if ($cfg.steamId) {
    try {
        $wl = Invoke-RestMethod ("https://api." + "steampowered" + ".com/IWishlistService/GetWishlist/v1/?steamid=$($cfg.steamId)") -Headers $hdr
        foreach ($item in $wl.response.items) { if ($item.appid) { [void]$wishIds.Add("$($item.appid)") } }
    } catch {}
}
$deals = [System.Collections.Generic.List[object]]::new()
$queries = @(
    "sort_by=&specials=1", "sort_by=Reviews_DESC&specials=1", "sort_by=Price_ASC&specials=1",
    "sort_by=Released_DESC&specials=1", "sort_by=Name_ASC&specials=1", "sort_by=Name_DESC&specials=1",
    "sort_by=Reviews_DESC&specials=1&maxprice=5", "sort_by=Reviews_DESC&specials=1&maxprice=10",
    "sort_by=Reviews_DESC&specials=1&maxprice=20", "sort_by=Reviews_DESC&specials=1&maxprice=40"
)
foreach ($q in $queries) {
    for ($start = 0; $start -lt 1000; $start += 50) {
        try { $r = Invoke-RestMethod "$base/search/results/?query&start=$start&count=100&category1=998&$q&cc=us&l=english&infinite=1" -Headers $hdr } catch { break }
        if (-not $r.results_html -or $r.results_html.Length -lt 200) { break }
        foreach ($row in ($r.results_html -split 'data-ds-appid="')) {
            if ($row -match '^(\d+)"' -and $row -match '-(\d+)%') {
                $id = $matches[1]; $d = [int]([regex]::Match($row, '-(\d+)%').Groups[1].Value)
                if ($d -lt 5 -and -not $wishIds.Contains($id)) { continue }
                $title = if ($row -match 'class="title"[^>]*>(.*?)</span>') { $matches[1] -replace '<.*?>','' } else { "App $id" }
                $rawImg = if ($row -match '<img[^>]+src="([^"]+)"') { $matches[1] } else { "" }
                $prices = [regex]::Matches($row, '\$(\d+\.\d{2})')
                $orig = if ($prices.Count -ge 1) { [double]$prices[0].Groups[1].Value } else { 0 }
                $sale = if ($prices.Count -ge 2) { [double]$prices[1].Groups[1].Value } else { $orig }
                $rev = if ($row -match 'search_review_summary\s+(positive|mixed|negative)') { $matches[1] } else { 'positive' }
                $tier = if ($rev -eq 'positive' -and $orig -ge 24.99) { 'top' } elseif ($rev -eq 'positive') { 'indie' } else { 'other' }
                $deals.Add([PSCustomObject]@{ id=$id; name=$title; disc=$d; orig=$orig; sale=$sale; tier=$tier; wish=$wishIds.Contains($id); img=($rawImg -replace 'capsule_sm_120','header'); fallback=$rawImg; url="$base/app/$id/" })
            }
        }
        Start-Sleep -Milliseconds 900
    }
}
foreach ($wid in $wishIds) {
    if (-not ($deals | Where-Object { $_.id -eq $wid })) {
        try {
            $d = (Invoke-RestMethod "$base/api/appdetails?appids=$wid&cc=us&filters=basic,price_overview" -Headers $hdr).$wid.data
            if ($d) {
                $p = $d.price_overview
                $n = if ($d.name) { $d.name } else { "App $wid" }
                $disc = if ($p) { [int]$p.discount_percent } else { 0 }
                $orig = if ($p) { [math]::Round($p.initial/100,2) } else { 0 }
                $sale = if ($p) { [math]::Round($p.final/100,2) } else { 0 }
                $img = if ($d.header_image) { $d.header_image } else { "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/$wid/header.jpg" }
                $deals.Add([PSCustomObject]@{ id=$wid; name=$n; disc=$disc; orig=$orig; sale=$sale; tier='top'; wish=$true; img=$img; fallback=$img; url="$base/app/$wid/" })
            }
        } catch {}
    }
}
$arr = @($deals | Group-Object id | ForEach-Object { $_.Group[0] } | Sort-Object @{E={$_.wish};Descending=$true}, @{E={$_.disc};Descending=$true})
Write-Host "Loaded $($arr.Count) unique deals ($($wishIds.Count) wishlist IDs tracked)!" -ForegroundColor Green
$schedOn = [bool](Get-ScheduledTask -TaskName "SteamDealsRadarMorning" -ErrorAction SilentlyContinue)
$json = if ($arr.Count -eq 1) { "[$($arr | ConvertTo-Json -Compress)]" } elseif (-not $arr) { "[]" } else { $arr | ConvertTo-Json -Compress }
$outFile = Join-Path $PWD.Path "ext\steam_deals.html"; $jsFile = Join-Path $PWD.Path "ext\deals_app.js"
@"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Steam Deals</title><link rel="icon" href="steam.ico"><style>
body{background:#1b2838;color:#c7d5e0;font-family:Arial,sans-serif;margin:0;padding:20px}
.top{max-width:1060px;margin:auto;display:flex;gap:8px;align-items:center;background:#171a21;padding:14px;border-radius:4px;flex-wrap:wrap}
h1{margin:0 auto 0 0;color:#fff;font-size:19px} input,select,button{background:#2a475e;color:#fff;border:1px solid #000;padding:8px;border-radius:3px}
button{background:#4c6b22;color:#beee11;font-weight:bold;cursor:pointer} button:hover{background:#5c802a} .off{background:#3d4450;color:#9fb2c3}
.list{max-width:1060px;margin:14px auto;display:flex;flex-direction:column;gap:8px}
.row{display:flex;align-items:center;background:#16202d;text-decoration:none;color:inherit;transition:.15s}.row:hover{background:#2a475e}
.row.w{border-left:4px solid #f5c518;background:#222c38} .wtag{background:#f5c518;color:#111;font-size:11px;font-weight:bold;padding:2px 6px;border-radius:3px;margin-left:8px}
.row img{width:184px;height:69px;object-fit:cover;background:#0e141b}.title{flex:1;padding:0 15px;font-size:15px;color:#fff}
.badge{background:#4c6b22;color:#beee11;font-weight:bold;font-size:18px;padding:10px 14px}
.prices{background:#00000044;padding:6px 14px;text-align:right;min-width:78px}.orig{text-decoration:line-through;color:#738895;font-size:11px}.sale{color:#beee11;font-size:15px;font-weight:bold}
</style></head><body><div class="top"><h1>STEAM DEALS (<span id="cnt">0</span>)</h1><input id="q" placeholder="Filter titles...">
<select id="tier"><option value="good" selected>All Quality (Positive)</option><option value="wish">★ Wishlist Only</option><option value="top">Top Titles ($25+ Base)</option><option value="indie">Indie & Budget Gems</option><option value="all">Include Mixed/Unrated</option></select>
<select id="maxp"><option value="9999" selected>Any Price</option><option value="20">Under $20</option><option value="10">Under $10</option><option value="5">Under $5</option></select>
<select id="min"><option value="5" selected>Any Discount (5%+)</option><option value="25">25%+ Off</option><option value="50">50%+ Off</option><option value="70">70%+ Off</option><option value="80">80%+ Off</option><option value="90">90%+ Off</option></select>
<select id="s"><option value="disc">Highest Discount %</option><option value="sale">Lowest Price</option><option value="name">Name A-Z</option></select>
<input id="sid" placeholder="17-digit SteamID64" value="$($cfg.steamId)" style="width:145px"><input id="wpct" type="number" value="$($cfg.minDiscount)" style="width:52px" title="Alert %"><button id="savew">★ Save</button>
<button id="sch" class="$(if($schedOn){''}else{'off'})">$(if($schedOn){'⏰ 8AM Auto: ON'}else{'⏰ 8AM Auto: OFF'})</button>
<button id="ref">↻ Refresh Live</button>
</div><div id="list" class="list"></div><iframe id="trig" style="display:none"></iframe><script src="deals_app.js"></script></body></html>
"@ | Set-Content -Path $outFile -Encoding UTF8

@"
const D=$json; let schOn=$($schedOn.ToString().ToLower());
const `$=id=>document.getElementById(id);
function saveWish(){const s=`$('sid').value.trim(),p=`$('wpct').value||50;if(!/^\d{17}`$/.test(s))return alert('Enter 17-digit SteamID64');`$('trig').src='steamdeals://set-wish/'+s+'/'+p;setTimeout(()=>location.href=location.pathname,9000);}
function toggleSched(){schOn=!schOn;const b=`$('sch');b.textContent=schOn?'⏰ 8AM Auto: ON':'⏰ 8AM Auto: OFF';b.className=schOn?'':'off';`$('trig').src=schOn?'steamdeals://sched-on':'steamdeals://sched-off';}
function refreshLive(){const b=`$('ref');b.disabled=true;b.textContent='Scanning...';`$('trig').src='steamdeals://refresh';setTimeout(()=>location.reload(),9000);}
function render(){const q=`$('q').value.toLowerCase(),t=`$('tier').value,mp=+`$('maxp').value,m=+`$('min').value,s=`$('s').value;
const f=D.filter(x=>(x.wish||x.disc>=m)&&x.sale<=mp&&x.name.toLowerCase().includes(q)&&(t==='all'||(t==='wish'&&x.wish)||(t==='good'&&x.tier!=='other')||x.tier===t)).sort((a,b)=>(b.wish-a.wish)||(s==='name'?a.name.localeCompare(b.name):s==='sale'?a.sale-b.sale:b.disc-a.disc));
`$('cnt').textContent=f.length;
`$('list').innerHTML=f.map(x=>'<a class="row'+(x.wish?' w':'')+'" href="'+x.url+'" target="_blank"><img src="'+x.img+'"><div class="title">'+x.name+(x.wish?'<span class="wtag">★ WISHLIST</span>':'')+'</div><div class="badge">-'+x.disc+'%</div><div class="prices"><div class="orig">$'+x.orig.toFixed(2)+'</div><div class="sale">$'+x.sale.toFixed(2)+'</div></div></a>').join('');}
['q','tier','maxp','min','s'].forEach(k=>`$(k).addEventListener(k==='q'?'input':'change',render));
`$('savew').onclick=saveWish; `$('sch').onclick=toggleSched; `$('ref').onclick=refreshLive;
const usp=new URLSearchParams(location.search),qs=usp.get('sid'),qw=usp.get('wids');if(qw){`$('trig').src='steamdeals://sync-wish/'+qw;setTimeout(()=>location.href=location.pathname,12000);}if(qs&&!`$('sid').value){`$('sid').value=qs;saveWish();}
(async()=>{try{const r=await fetch('https://store.steampowered.com/dynamicstore/userdata/',{credentials:'include'});const j=await r.json();const ids=(j.rgWishlist||[]).map(String);if(!ids.length)return;localStorage.setItem('wishIds',JSON.stringify(ids));const have=new Set(D.map(x=>String(x.id)));D.forEach(x=>{if(ids.includes(String(x.id)))x.wish=true;});render();const miss=ids.filter(id=>!have.has(id));for(let i=0;i<miss.length;i+=40){const b=miss.slice(i,i+40).join(',');const d=await(await fetch('https://store.steampowered.com/api/appdetails?appids='+b+'&cc=us&filters=price_overview')).json();for(const id of Object.keys(d)){const info=d[id]&&d[id].data;if(info&&info.price_overview&&info.price_overview.discount_percent>0){const p=info.price_overview;D.push({id:id,name:(info.name||'App '+id),disc:p.discount_percent,orig:p.initial/100,sale:p.final/100,tier:'top',wish:true,img:(info.header_image||'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/header.jpg'),fallback:'https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/'+id+'/capsule_184x69.jpg',url:'https://store.steampowered.com/app/'+id+'/'});}}render();}}catch(e){}})();
render();
"@ | Set-Content -Path $jsFile -Encoding UTF8

$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe","$env:ProgramFiles\Google\Chrome\Application\chrome.exe","${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe","$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $NoOpen -and $brave) { Start-Process $brave $outFile }










.Root)brave-extensions\steam-deals-radar\ext" }
    if (Test-Path $d) { Copy-Item "$PSScriptRoot\ext\deals_app.js", "$PSScriptRoot\ext\steam_deals.html" $d -Force -ErrorAction SilentlyContinue }
}

$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe","$env:ProgramFiles\Google\Chrome\Application\chrome.exe","${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe","$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $NoOpen -and $brave) { Start-Process $brave $outFile }











$repo = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root "steam-deals-radar" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($repo -and $PWD.Path -ne $repo) { Set-Location $repo }
$base = "https://store." + "steampowered" + ".com"; $cdn = "https://shared.fastly." + "steamstatic" + ".com/store_item_assets/steam/apps"
$deals = [System.Collections.Generic.List[object]]::new()
for ($start = 0; $start -lt 600; $start += 100) {
    Write-Host "Scanning deals $($start + 1)..$($start + 100)..." -ForegroundColor DarkCyan
    try { $r = Invoke-RestMethod "$base/search/results/?query&start=$start&count=100&specials=1&category1=998&cc=us&l=english&infinite=1" } catch { break }
    foreach ($row in ($r.results_html -split '<a\s+href=')) {
        if ($row -match 'data-ds-appid="(\d+)"' -and $row -match 'discount_pct">-(\d+)%') {
            $d = [int]$matches[1]; if ($d -lt 50) { continue }
            $id = if ($row -match 'data-ds-appid="(\d+)"') { $matches[1] } else { continue }
            $title = if ($row -match 'class="title">(.*?)</span>') { $matches[1] -replace '<.*?>','' } else { "App $id" }
            $orig = if ($row -match 'discount_original_price">\$([\d\.]+)') { [double]$matches[1] } else { 0 }
            $sale = if ($row -match 'discount_final_price">\$([\d\.]+)') { [double]$matches[1] } else { 0 }
            $rev = if ($row -match 'search_review_summary\s+(positive|mixed|negative)') { $matches[1] } else { 'none' }
            $tier = if ($rev -eq 'positive' -and $orig -ge 24.99) { 'top' } elseif ($rev -eq 'positive') { 'indie' } else { 'other' }
            $deals.Add([PSCustomObject]@{ id=$id; name=$title; disc=$d; orig=$orig; sale=$sale; tier=$tier; img="$cdn/$id/header.jpg"; url="$base/app/$id/" })
        }
    }
    Start-Sleep -Milliseconds 350
}
$arr = @($deals | Group-Object id | ForEach-Object { $_.Group[0] } | Sort-Object disc -Descending)
$json = if ($arr.Count -eq 1) { "[$($arr | ConvertTo-Json -Compress)]" } elseif (-not $arr) { "[]" } else { $arr | ConvertTo-Json -Compress }
$outFile = Join-Path $PWD.Path "steam_deals.html"
@"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Steam Deals</title><link rel="icon" href="steam.ico"><style>
body{background:#1b2838;color:#c7d5e0;font-family:Arial,sans-serif;margin:0;padding:20px}
.top{max-width:1040px;margin:auto;display:flex;gap:8px;align-items:center;background:#171a21;padding:14px;border-radius:4px;flex-wrap:wrap}
h1{margin:0 auto 0 0;color:#fff;font-size:19px;letter-spacing:.5px} input,select{background:#2a475e;color:#fff;border:1px solid #000;padding:8px;border-radius:3px}
.list{max-width:1040px;margin:14px auto;display:flex;flex-direction:column;gap:8px}
.row{display:flex;align-items:center;background:#16202d;text-decoration:none;color:inherit;transition:.15s}.row:hover{background:#2a475e}
.row img{width:184px;height:69px;object-fit:cover;background:#0e141b}.title{flex:1;padding:0 15px;font-size:15px;color:#fff}
.badge{background:#4c6b22;color:#beee11;font-weight:bold;font-size:18px;padding:10px 14px}
.prices{background:#00000044;padding:6px 14px;text-align:right;min-width:78px}.orig{text-decoration:line-through;color:#738895;font-size:11px}.sale{color:#beee11;font-size:15px;font-weight:bold}
</style></head><body><div class="top"><h1>STEAM DEALS (<span id="cnt">0</span>)</h1><input id="q" placeholder="Filter titles..." oninput="render()">
<select id="tier" onchange="render()"><option value="good" selected>All Quality (Positive Reviews)</option><option value="top">Top Titles ($25+ Base, Positive)</option><option value="indie">Indie & Budget Gems (Positive)</option><option value="all">Include Mixed/Unrated</option></select>
<select id="min" onchange="render()"><option value="50" selected>50%+ Off</option><option value="70">70%+ Off</option><option value="80">80%+ Off</option><option value="90">90%+ Off</option></select>
<select id="s" onchange="render()"><option value="disc">Highest Discount %</option><option value="sale">Lowest Price</option><option value="name">Name A-Z</option></select>
</div><div id="list" class="list"></div><script>
const D=$json; function render(){const q=document.getElementById('q').value.toLowerCase(),t=document.getElementById('tier').value,m=+document.getElementById('min').value,s=document.getElementById('s').value;
const f=D.filter(x=>x.disc>=m && x.name.toLowerCase().includes(q) && (t==='all'||(t==='good'&&x.tier!=='other')||x.tier===t)).sort((a,b)=>s==='name'?a.name.localeCompare(b.name):s==='sale'?a.sale-b.sale:b.disc-a.disc);
document.getElementById('cnt').textContent=f.length;
document.getElementById('list').innerHTML=f.map(x=>'<a class="row" href="'+x.url+'" target="_blank"><img src="'+x.img+'" onerror="this.onerror=null;this.src=\'$cdn/'+x.id+'/capsule_184x69.jpg\'"><div class="title">'+x.name+'</div><div class="badge">-'+x.disc+'%</div><div class="prices"><div class="orig">$'+x.orig.toFixed(2)+'</div><div class="sale">$'+x.sale.toFixed(2)+'</div></div></a>').join('');}
render();</script></body></html>
"@ | Set-Content -Path $outFile -Encoding UTF8
$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($brave) { Start-Process $brave $outFile }

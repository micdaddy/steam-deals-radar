param([switch]$NoOpen)
$repo = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root "steam-deals-radar" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($repo -and $PWD.Path -ne $repo) { Set-Location $repo }
$base = "https://store." + "steampowered" + ".com"; $hdr = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
$deals = [System.Collections.Generic.List[object]]::new()
foreach ($sort in @("", "Reviews_DESC", "Price_ASC")) {
    for ($start = 0; $start -lt 1000; $start += 100) {
        try { $r = Invoke-RestMethod "$base/search/results/?query&start=$start&count=100&specials=1&category1=998&sort_by=$sort&cc=us&l=english&infinite=1" -Headers $hdr } catch { break }
        if (-not $r.results_html -or $r.results_html.Length -lt 200) { break }
        foreach ($row in ($r.results_html -split 'data-ds-appid="')) {
            if ($row -match '^(\d+)"' -and $row -match '-(\d+)%') {
                $id = $matches[1]; $d = [int]([regex]::Match($row, '-(\d+)%').Groups[1].Value); if ($d -lt 50) { continue }
                $title = if ($row -match 'class="title"[^>]*>(.*?)</span>') { $matches[1] -replace '<.*?>','' } else { "App $id" }
                $rawImg = if ($row -match '<img[^>]+src="([^"]+)"') { $matches[1] } else { "" }
                $prices = [regex]::Matches($row, '\$(\d+\.\d{2})')
                $orig = if ($prices.Count -ge 1) { [double]$prices[0].Groups[1].Value } else { 0 }
                $sale = if ($prices.Count -ge 2) { [double]$prices[1].Groups[1].Value } else { $orig }
                $rev = if ($row -match 'search_review_summary\s+(positive|mixed|negative)') { $matches[1] } else { 'positive' }
                $tier = if ($rev -eq 'positive' -and $orig -ge 24.99) { 'top' } elseif ($rev -eq 'positive') { 'indie' } else { 'other' }
                $deals.Add([PSCustomObject]@{ id=$id; name=$title; disc=$d; orig=$orig; sale=$sale; tier=$tier; img=($rawImg -replace 'capsule_sm_120','header'); fallback=$rawImg; url="$base/app/$id/" })
            }
        }
        Start-Sleep -Milliseconds 400
    }
}
$arr = @($deals | Group-Object id | ForEach-Object { $_.Group[0] } | Sort-Object disc -Descending)
$json = if ($arr.Count -eq 1) { "[$($arr | ConvertTo-Json -Compress)]" } elseif (-not $arr) { "[]" } else { $arr | ConvertTo-Json -Compress }
$outFile = Join-Path $PWD.Path "steam_deals.html"
@"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Steam Deals</title><link rel="icon" href="steam.ico"><style>
body{background:#1b2838;color:#c7d5e0;font-family:Arial,sans-serif;margin:0;padding:20px}
.top{max-width:1040px;margin:auto;display:flex;gap:8px;align-items:center;background:#171a21;padding:14px;border-radius:4px;flex-wrap:wrap}
h1{margin:0 auto 0 0;color:#fff;font-size:19px} input,select,button{background:#2a475e;color:#fff;border:1px solid #000;padding:8px;border-radius:3px}
button{background:#4c6b22;color:#beee11;font-weight:bold;cursor:pointer} button:hover{background:#5c802a} button:disabled{opacity:.6;cursor:wait}
.list{max-width:1040px;margin:14px auto;display:flex;flex-direction:column;gap:8px}
.row{display:flex;align-items:center;background:#16202d;text-decoration:none;color:inherit;transition:.15s}.row:hover{background:#2a475e}
.row img{width:184px;height:69px;object-fit:cover;background:#0e141b}.title{flex:1;padding:0 15px;font-size:15px;color:#fff}
.badge{background:#4c6b22;color:#beee11;font-weight:bold;font-size:18px;padding:10px 14px}
.prices{background:#00000044;padding:6px 14px;text-align:right;min-width:78px}.orig{text-decoration:line-through;color:#738895;font-size:11px}.sale{color:#beee11;font-size:15px;font-weight:bold}
</style></head><body><div class="top"><h1>STEAM DEALS (<span id="cnt">0</span>)</h1><input id="q" placeholder="Filter titles..." oninput="render()">
<select id="tier" onchange="render()"><option value="good" selected>All Quality (Positive Reviews)</option><option value="top">Top Titles ($25+ Base, Positive)</option><option value="indie">Indie & Budget Gems (Positive)</option><option value="all">Include Mixed/Unrated</option></select>
<select id="maxp" onchange="render()"><option value="9999" selected>Any Price</option><option value="20">Under $20</option><option value="10">Under $10</option><option value="5">Under $5</option></select>
<select id="min" onchange="render()"><option value="50" selected>50%+ Off</option><option value="70">70%+ Off</option><option value="80">80%+ Off</option><option value="90">90%+ Off</option></select>
<select id="s" onchange="render()"><option value="disc">Highest Discount %</option><option value="sale">Lowest Price</option><option value="name">Name A-Z</option></select>
<button id="ref" onclick="refreshLive()">↻ Refresh Live</button>
</div><div id="list" class="list"></div><iframe id="trig" style="display:none"></iframe><script>
const D=$json; function refreshLive(){const b=document.getElementById('ref');b.disabled=true;b.textContent='Scanning...';document.getElementById('trig').src='steamdeals://refresh';setTimeout(()=>location.reload(),7000);}
function render(){const q=document.getElementById('q').value.toLowerCase(),t=document.getElementById('tier').value,mp=+document.getElementById('maxp').value,m=+document.getElementById('min').value,s=document.getElementById('s').value;
const f=D.filter(x=>x.disc>=m && x.sale<=mp && x.name.toLowerCase().includes(q) && (t==='all'||(t==='good'&&x.tier!=='other')||x.tier===t)).sort((a,b)=>s==='name'?a.name.localeCompare(b.name):s==='sale'?a.sale-b.sale:b.disc-a.disc);
document.getElementById('cnt').textContent=f.length;
document.getElementById('list').innerHTML=f.map(x=>'<a class="row" href="'+x.url+'" target="_blank"><img src="'+x.img+'" onerror="this.onerror=null;this.src=\''+x.fallback+'\'"><div class="title">'+x.name+'</div><div class="badge">-'+x.disc+'%</div><div class="prices"><div class="orig">$'+x.orig.toFixed(2)+'</div><div class="sale">$'+x.sale.toFixed(2)+'</div></div></a>').join('');}
render();</script></body></html>
"@ | Set-Content -Path $outFile -Encoding UTF8
$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe","${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $NoOpen -and $brave) { Start-Process $brave $outFile }

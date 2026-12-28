"""Build the offline preview and a reproducible shell/ASP package. Python 3.9+."""
import gzip, hashlib, io, tarfile, json
from flowseal import profiles
from pathlib import Path
from engine import payload
from geosite import catalog
groups,geo_files=catalog()
base = Path(__file__).resolve().parent
src, dist = base/'src', base/'dist'
dist.mkdir(exist_ok=True)
def source(name):
    return (src/name).read_text(encoding="utf-8")
def page(demo):
    head = '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>ZapretUI Classic</title>'
    panel = source('panel.html')
    js = source('panel.js').replace('// TRANSPORT',source('preview.js' if demo else 'router.js')).replace('// STRATEGIES',source('strategy.js'))
    js = js.replace('// GAME_EDITOR',source('game.js'))
    js = js.replace('/* FLOW_PROFILES */{}',json.dumps(profiles,separators=(',',':')).replace('<',r'\u003c'))
    if demo:
        js=js.replace("/* GEO_PREVIEW */{}",json.dumps(groups,separators=(",",":")))
        head += '<style>'+source('preview.css')+'</style>'
        panel = source('preview.html').replace('<!-- PANEL -->',panel)
        body='<body>'
    else:
        head += '<link rel="stylesheet" href="/index_style.css"><link rel="stylesheet" href="/form_style.css">'
        for file in ['js/jquery','js/httpApi','state','general','popup','help','validator','client_function','form']:
            head += '<script src="/'+file+'.js"></script>'
        body = '<body class="bg" onload="show_menu()"><div id="TopBanner"></div><div id="Loading" class="popup_bg"></div>'
        panel = '''<table class="content" align="center" cellpadding="0" cellspacing="0"><tr><td width="17"></td>
<td valign="top" width="202"><div id="mainMenu"></div><div id="subMenu"></div></td>
<td valign="top"><div id="tabMenu" class="submenuBlock"></div><div style="width:760px">''' + panel + '</div></td></tr></table><div id="footer"></div>'
    return head+'<style>'+source('panel.css')+'</style></head>'+body+panel+'<script>\n'+js+'\n</script></body></html>\n'
(dist/'Preview.html').write_bytes(page(True).encode())
geo=source('geosite.awk')
assert "'" not in geo
awk=source('strategy.awk')
assert "'" not in awk
def portable(name):
    return source(name).replace('# PORTABLE',source('portable.sh'))
files={'index.asp':page(False).encode(),'zapretui.sh':portable('zapretui.sh').replace('# STRATEGY_AWK',awk).replace('# GEOSITE_AWK',geo).encode()}
files['install.sh']=portable('install.sh').encode()
files.update(payload())
files.update(geo_files)
def checksum(content):
    return hashlib.sha256(content).hexdigest()
files['SHA256SUMS']=''.join(f'{checksum(data)}  {name}\n' for name,data in files.items()).encode()
version='1.5.0'
package=dist/f'zapretui-{version}.tar.gz'
with package.open('wb') as out, gzip.GzipFile(filename='',mode='wb',fileobj=out,mtime=0) as stream,tarfile.open(fileobj=stream,mode='w') as archive:
    for name,data in files.items():
        item=tarfile.TarInfo('zapretui/'+name)
        item.mode=0o755 if name.endswith('.sh') or name.startswith('cpu/') else 0o644
        item.size=len(data)
        archive.addfile(item,io.BytesIO(data))
digest=checksum(package.read_bytes())+'  '+package.name+'\n'
(dist/'SHA256SUMS').write_bytes(digest.encode())
bootstrap=portable('bootstrap.sh').replace('@VERSION@',version).replace('@SHA256@',digest.split()[0])
(base/'install.sh').write_bytes(bootstrap.encode())
print(digest)
print('Archive',package.stat().st_size,'bytes; JFFS',sum(len(files[x]) for x in ('index.asp','zapretui.sh')),'bytes')
for cpu in ('aarch64','armv7'):
    sizes=[len(v) for k,v in files.items() if k.startswith('runtime/') or k=='cpu/'+cpu]
    print(cpu, 'USB bytes',sum(sizes),'with 4 KiB file blocks',sum((s+4095)//4096*4096 for s in sizes))

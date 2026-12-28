"""Pack only the two verified Linux executables and the required data files."""
from pathlib import Path
from flowseal import service_fragment
import hashlib,json
root=Path(__file__).parent
def payload():
    vendor=root/'vendor'
    files={}
    for name,digest in json.loads((vendor/'hashes.json').read_text()).items():
        data=(vendor/name).read_bytes()
        if hashlib.sha256(data).hexdigest()!=digest:raise ValueError(name)
        path={'nfqws-arm':'cpu/armv7','nfqws-arm64':'cpu/aarch64'}.get(name,'runtime/'+name)
        files[path]=data
    for name in ('LICENSE-Flowseal.txt','LICENSE-zapret.txt'):
        files['runtime/'+name]=(vendor/name).read_bytes()
    for name in ('user','exclude','auto','ipinclude','ipexclude'):
        files['runtime/lists/'+name+'.list']=b''
    files['runtime/launcher.sh']=(root/'src/launcher.sh').read_text().replace('# FLOW',service_fragment()).encode()
    files['runtime/strategy.awk']=(root/'src/strategy.awk').read_text().encode()
    files['runtime/game.awk']=(root/'src/game.awk').read_text().encode()
    files['runtime/game.conf']=b'off:ipset:1024-65535:1024-65535\n'
    for parser in ('ipset','xrayip'):
        files['runtime/'+parser+'.awk']=((root/'src/ipv4.awk').read_text()+(root/'src'/(parser+'.awk')).read_text()).encode()
    files['runtime/nfqws.conf']=b'''ISP_INTERFACE=auto
MODE_FILTER=hostlist
NFQWS_OPT="--filter-tcp=80,443 --dpi-desync=multisplit --dpi-desync-split-pos=1 <HOSTLIST>"
# ZapretUI begin f14
ZUI_ALT=f14
# ZapretUI end
'''
    files['runtime/version']=b'ZapretUI Classic 1.5.0 / nfqws v72.13\n'
    return files

"""Import verified release data only. Never run a Windows batch or executable."""
import hashlib, json, re, tarfile, zipfile
from pathlib import Path
out=Path('vendor')
z=Path('.work/z.tgz')
f=Path('.work/f.zip')
assert hashlib.sha256(z.read_bytes()).hexdigest()=='25c74e6c5f48963fa244c2955e76694a07c39447245a0457e2efdc74b3317e68'
assert hashlib.sha256(f.read_bytes()).hexdigest()=='65743a6e1e4cdffb0a7d7cdd760f0cbfb9f36292ae248067b29c6c914ea3cfd0'
with tarfile.open(z) as t:
    for c in ('arm','arm64'):
        (out/('nfqws-'+c)).write_bytes(t.extractfile('zapret-v72.13/binaries/linux-'+c+'/nfqws').read())
    (out/'LICENSE-zapret.txt').write_bytes(t.extractfile('zapret-v72.13/docs/LICENSE.txt').read())
a=zipfile.ZipFile(f)
assert a.comment==b'176f56dc3f11ce5915c26abcdde903f93d835b64'
def get(n):
    return a.read('zapret-discord-youtube-1.10.4/'+n)
(out/'LICENSE-Flowseal.txt').write_bytes(get('LICENSE.txt').replace(b'\r',b''))
(out/'blobs').mkdir(exist_ok=True)
names=['ALT']+['ALT'+str(i) for i in range(2,14)]+['General','FAKE TLS AUTO ALT','FAKE TLS AUTO ALT2','FAKE TLS AUTO ALT3','FAKE TLS AUTO','SIMPLE FAKE ALT','SIMPLE FAKE ALT2','SIMPLE FAKE','EXP']
d={}
for i,name in enumerate(names,1):
    p=dict(name=name,web='',youtube='',media='',voice='',quic='',game_tcp='',game_udp='')
    file='general'+('' if name=='General' else ' ('+name+')')+'.bat'
    for l in get(file).decode('utf-8-sig').splitlines():
        if not l.startswith('--filter') or ('ipset-all' in l and 'GameFilter' not in l): continue
        key={'--filter-tcp=%GameFilterTCP%':'game_tcp','--filter-udp=%GameFilterUDP%':'game_udp',
          '--filter-udp=443':'quic','--filter-l7=quic':'quic','--filter-udp=19294-19344,50000-50100':'voice',
          '--filter-tcp=2053,2083,2087,2096,8443':'media','--filter-tcp=443':'youtube',
          '--filter-tcp=80,443':'web','--filter-l3=ipv4':'web'}[l.split()[0]]
        args=[]
        for x in l.split():
            if x.startswith(('--hostlist','--ipset','--filter-tcp','--filter-udp','--filter-l3')) or x in ['--new','^']:continue
            if '%BIN%' in x:
                blob=x.split('%BIN%')[1].strip('"')
                assert re.fullmatch(r'[\w-]+\.bin',blob)
                (out/'blobs'/blob).write_bytes(get('bin/'+blob))
                x=x.split('=')[0]+'=@/opt/share/zapretui/blobs/'+blob
            args.append(x.replace('^!','!'))
        assert not p[key]
        p[key]=' '.join(args)
    assert p['web'] and p['voice'] and p['quic'] and p['game_tcp'] and p['game_udp']
    d['f%02d'%i]=p
(out/'flowseal.json').write_text(json.dumps(dict(source=a.comment.decode(),youtube=get('lists/list-google.txt').decode().split(),profiles=d),indent=2)+'\n',encoding='utf-8',newline='\n')
(out/'hashes.json').write_text(json.dumps({str(x.relative_to(out).as_posix()):hashlib.sha256(x.read_bytes()).hexdigest() for x in sorted([*out.glob('nfqws-*arm*'),*out.glob('blobs/*')])},indent=2)+'\n',newline='\n')

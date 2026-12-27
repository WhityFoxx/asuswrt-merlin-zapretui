"""Offline installer smoke test. Never runs third-party binaries or touches a router."""
from pathlib import Path
import tempfile,hashlib,subprocess,re,tarfile,os
base=Path(__file__).resolve().parents[1]
shell=r'C:\Program Files\Git\bin\bash.exe' if os.name=='nt' else '/bin/sh'
with tempfile.TemporaryDirectory() as temp:
    root=Path(temp)
    def write(path,data):
        dest=root/path
        dest.parent.mkdir(parents=True,exist_ok=True)
        dest.write_bytes(data if isinstance(data,bytes) else data.encode())
        dest.chmod(0o755)
        return dest
    def execute(ok=True):
        p=subprocess.run([shell,'install.sh'],cwd=root,text=True,capture_output=True,timeout=45)
        assert (p.returncode==0)==ok,(p.stdout,p.stderr)
        return p
    with tarfile.open(base/'dist'/'zapretui-0.3.4.tar.gz') as arc:
        files={str(Path(m.name).relative_to('zapretui')).replace('\\','/'):arc.extractfile(m).read() for m in arc}
    for line in files.pop('SHA256SUMS').decode().splitlines():
        sha,name=line.split()
        assert hashlib.sha256(files[name]).hexdigest()==sha
    assert b'--hostlist-auto-debug=' not in files['runtime/nfqws2.conf']
    if os.name=='nt':
        name='Install-ZapretUI.ps1'
        write(name,(base/name).read_bytes())
        manifest=(base/'dist'/'SHA256SUMS').read_bytes()
        write('dist/SHA256SUMS',manifest)
        package='dist/'+manifest.decode().split()[1]
        write(package,(base/package).read_bytes())
        def verify():
            return subprocess.run(['powershell.exe','-NoProfile','-File',name,'-Router','admin@router.test','-WhatIf'],
                                  cwd=root,capture_output=True,timeout=15)
        p=verify()
        assert p.returncode==0 and manifest.split()[0] in p.stdout,(p.stdout,p.stderr)
        write(package,b'corrupt')
        p=verify()
        assert p.returncode!=0 and b'checksum mismatch' in p.stderr,p.stderr
        print('PowerShell -WhatIf accepted verified archive and rejected damaged copy')
    for name in ['install.sh','zapretui.sh','runtime/service.sh','runtime/launcher.sh','runtime/nfqws2.conf']:
        assert b'mktemp' not in files[name],name
        subprocess.run([shell,'-n'],input=files[name],check=True)
    assert b'mktemp' not in (base/'install.sh').read_bytes()
    for arch in ['aarch64','armv7']:
        files['cpu/'+arch]=('#!/bin/sh\n[ "$1" = --version ] || exit 1\necho '+arch+' >>test-executions\n').encode()
    files['zapretui.sh']=b'#!/bin/sh\n# zapretui-hook\n[ ! -f fail-gui ] || exit 1\necho "$1" >> actions\n'
    script=files['install.sh'].decode().replace('export PATH=','export PATH=$PATH:')
    script=re.sub(r'(?<![A-Za-z0-9])/(jffs|opt|usr/sbin/helper.sh|sys)/?',lambda m:'./mock'+m[0],script)
    script=script.replace('umask 077','''umask 077
nvram(){ case "$2" in jffs2_scripts) echo 1;;rc_support) echo am_addons;;esac; }
ip(){ echo default via 1.2.3.4 dev eth0; }
pidof(){ return 1; }
uname(){ echo aarch64; }
df(){ echo "disk 102400 1000 101400 1% /"; }
''')
    files['install.sh']=script.encode()
    for name,data in files.items():write(name,data)
    write('SHA256SUMS',''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in files.items()))
    write('mock/usr/sbin/helper.sh','')
    write('mock/opt/bin/opkg','#!/bin/sh\nexit 1\n')
    write('mock/sys/class/net/eth0/up','')
    xray=write('mock/opt/etc/xray/config.json','untouched')
    swap=write('mock/opt/swapfile','untouched')
    (root/'mock/jffs/scripts').mkdir(parents=True)
    write('cpu/aarch64','bad')
    execute(False)
    assert not (root/'test-executions').exists()
    write('cpu/aarch64',files['cpu/aarch64'])
    sentinel=write('fail-gui','')
    execute(False)
    assert not (root/'mock/jffs/addons/zapretui').exists()
    assert not list((root/'mock/jffs/addons').glob('.zapretui.*'))
    sentinel.unlink()
    execute()
    conf=root/'mock/opt/share/zapretui/nfqws2.conf'
    assert 'ISP_INTERFACE="eth0"' in conf.read_text()
    assert 'NFQWS_EXTRA_ARGS="$MODE_LIST"' in conf.read_text()
    assert (root/'test-executions').read_text()=='aarch64\n'
    assert (root/'actions').read_text()=='install\nresources\n'
    conf.write_bytes(b'preserve my configuration\n')
    launcher=conf.with_name('launcher.sh')
    service=conf.with_name('service.sh')
    if os.environ.get('ZUI_PREVIOUS_BUNDLE'):
        with tarfile.open(os.environ['ZUI_PREVIOUS_BUNDLE']) as previous:
            service.write_bytes(previous.extractfile('zapretui/runtime/service.sh').read())
        assert b'# ZapretUI Flowseal v1' not in service.read_bytes()
        execute()
        assert service.read_bytes()==files['runtime/service.sh']
        print('Managed service upgrade passed')
    service.write_bytes(b'#!/bin/sh\n# custom service\n')
    launcher.write_bytes(b'#!/bin/sh\n# local changes\n')
    execute()
    assert b'local changes' in launcher.read_bytes()
    assert b'custom service' in service.read_bytes()
    launcher.write_bytes((base/'tests'/'launcher-0.3.0.fixture').read_bytes())
    execute()
    assert launcher.read_bytes()==files['runtime/launcher.sh']
    assert conf.read_text()=='preserve my configuration\n'
    assert (root/'test-executions').read_text()=='aarch64\n'
    assert swap.read_text()==xray.read_text()=='untouched'
    print('OK: checksums, syntax, simulated install, ARM selection, WAN detection, repeat installation, Xray and swap preserved')

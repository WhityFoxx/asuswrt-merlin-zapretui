"""Exercise the packaged script against fake services inside a disposable filesystem."""
from pathlib import Path
import base64, json, os, re, subprocess, tempfile, tarfile
base=Path(__file__).resolve().parents[1]
shell=r'C:\Program Files\Git\bin\bash.exe' if os.name=='nt' else '/bin/sh'
with tempfile.TemporaryDirectory() as folder:
    root=Path(folder)
    def write(path,data):
        dest=root/path
        dest.parent.mkdir(exist_ok=True,parents=True)
        dest.write_bytes(data.encode())
        dest.chmod(0o755)
        return dest
    def run(*args,check=True):
        result=subprocess.run([shell,'test.sh',*args],cwd=root,text=True,capture_output=True,timeout=25)
        if check and result.returncode:
            raise AssertionError((args,result.stdout,result.stderr))
        return result
    with tarfile.open(base/'dist'/'zapretui-0.3.4.tar.gz') as tar:
        script=tar.extractfile('zapretui/zapretui.sh').read().decode()
    script=script.replace('export PATH=', 'export PATH=$PATH:')
    script=re.sub(r'(?<![a-zA-Z])/(tmp|opt|usr/sbin/helper.sh|proc|www|jffs)/?',lambda m:'./mock'+m[0],script)
    script=script.replace('ln -s "$APP/index.asp"', 'ln -s "$PWD/$APP/index.asp"').replace('= "$APP/index.asp" ]','= "$PWD/$APP/index.asp" ]')
    script=script.replace('umask 077','''umask 077
nvram(){ case "$2" in productid) echo RT-AX58U;; jffs2_scripts) echo 1;; rc_support) echo am_addons;; esac; }
mount(){ return 0; }
pidof(){ [ -f mock/classic-up ] && echo 123; }
''')
    if os.name=='nt': # Git Bash emulates ln -s by copying the file.
        script=script.replace('mount(){', """readlink(){ if [ -f "$1" ] && cmp -s "$1" "$APP/index.asp"; then echo "$PWD/$APP/index.asp";fi; }
mount(){""").replace('[ -L "$pagefile" ] || ln','[ -f "$pagefile" ] || ln')
    write('test.sh',script)
    write('mock/jffs/addons/zapretui/index.asp','test')
    write('mock/jffs/addons/zapretui/zapretui.sh','#!/bin/sh\nexit 0\n')
    write('mock/usr/sbin/helper.sh','am_get_webui_page(){ am_webui_page=user3.asp; }\n')
    write('mock/proc/mounts','')
    write('mock/proc/net/netfilter/nfnetlink_queue','300 2000 6 2 0 1 4 216 1\n')
    cmdline=write('mock/proc/222/cmdline','./mock/opt/usr/bin/nfqws2\0--daemon\0')
    write('mock/proc/222/status','VmRSS: 7296 kB\n')
    write('mock/proc/meminfo','MemTotal: 500000 kB\nMemAvailable: 98100 kB\nSwapTotal: 2000000 kB\nSwapFree: 1990000 kB\n')
    write('mock/www/require/modules/menuTree.js','''index: "menu_VPN",
{url: "user2.asp", tabName: "X-RAY"},
{url: "NULL", tabName: "__INHERIT__"}
index: "menu_Firewall",
{url: "NULL", tabName: "__INHERIT__"}
''')
    (root/'mock/tmp').mkdir()
    original='#!/bin/sh\necho original\nexit 0\n'
    hooks=write('mock/jffs/scripts/services-start',original)
    conf=write('mock/opt/etc/nfqws2/nfqws2.conf','''ISP_INTERFACE="eth0"
MODE_LIST="list"
MODE_ALL="all"
MODE_AUTO="auto"
NFQWS_EXTRA_ARGS="$MODE_LIST"
TCP_PORTS=80,443
NFQUEUE_NUM=300
NFQWS_BASE_ARGS="--lua-init=@/opt/etc/nfqws2/lua/zapret-antidpi.lua
--blob=tls_clienthello:hello --blob=quic_initial:hello"
NFQWS_ARGS="--filter-tcp=443
--payload=tls_client_hello"
NFQWS_ARGS_QUIC="saved"
''')
    hosts=write('mock/opt/etc/nfqws2/lists/user.list','# leave alone\none.net\n')
    exclude=write('mock/opt/etc/nfqws2/lists/exclude.list','two.net\n')
    pid=write('mock/opt/var/run/nfqws2.pid','222\n')
    init=write('mock/opt/etc/init.d/S51nfqws2','''#!/bin/sh
echo "$1" >> mock/actions
if grep -q bad.net mock/opt/etc/nfqws2/lists/user.list; then exit 1;fi
if grep -q 'multisplit:pos=61' mock/opt/etc/nfqws2/nfqws2.conf;then exit 1;fi
case "$1" in stop) rm -f mock/opt/var/run/nfqws2.pid;; *)echo 222 > mock/opt/var/run/nfqws2.pid;;esac
''')
    empty=write('mock/jffs/scripts/service-event-end','')
    occupied=write('mock/www/user/user3.asp','another addon')
    assert run('install',check=False).returncode and occupied.read_text()=='another addon'
    occupied.unlink()
    run('install')
    run('install')
    assert empty.read_text().count('zapretui-hook')==1
    assert hooks.read_text().count('zapretui-hook')==1
    menu=(root/'mock/tmp/menuTree.js').read_text()
    assert menu.count('zapretui-tab')==1 and menu.index('X-RAY')<menu.index('zapretui-tab')<menu.index('NULL')
    for hook in [hooks,hooks.with_name('service-event-end')]:
        subprocess.run([shell,'-n',str(hook.name)],cwd=hook.parent,check=True)
    data=root/'mock/www/user/zapretui/state.json'
    seq=0
    def send(op,value='',expect='ok'):
        global seq
        seq+=1
        arg=base64.urlsafe_b64encode(value.encode()).decode().strip('=') if op in 'abde' else value
        tok=f'zui{seq:08x}{op}{arg}'
        res=run('event',*(['restart',tok] if seq%2 else ['restart_'+tok]))
        info=json.loads((data.with_name('upload.json') if op=='c' else data).read_text())
        assert info['id']==f'{seq:08x}' and info['result']==expect,(info,res.stderr)
        return info
    run('event','restart zuiaabbccddq')
    assert json.loads(data.read_text())['id']=='aabbccdd'
    s=send('q')
    assert s['strategy']=='base'
    assert s['resources']['zapret']==7296 and s['resources']['available']==98100 and s['resources']['swapUsed']==10000
    saved=conf.read_bytes()
    token='2-s-2-d-1-1-3-6'
    send('p','baseX2-s-65-d-1-1-3-6','invalid')
    send('p','baseX2-s-61-d-1-1-3-6','rollback')
    assert conf.read_bytes()==saved
    assert send('p','baseX'+token)['strategy']==token
    assert 'multidisorder:pos=1,midsld' in conf.read_text()
    send('p','baseX'+token,'changed')
    assert send('p',token+'Xbase')['strategy']=='base'
    assert conf.read_bytes()==saved
    assert (s['mode'],s['pid'],s['packets'],s['drops'],s['include'])==('list','222','216','5',['one.net']),s
    assert send('a','new.net')['include']==['one.net','new.net']
    send('b','new.net','conflict')
    send('a','one.net','duplicate')
    send('a','bad.net','rollback')
    assert send('q')['lastResult']=='rollback'
    assert 'bad.net' not in hosts.read_text()
    send('a','invalid value','invalid')
    send('d','new.net')
    assert hosts.read_text()=='# leave alone\none.net\n'
    def batch(dest,lines,expect='ok',skip_commit=False):
        body=base64.urlsafe_b64encode(lines.encode()).decode().rstrip('=')
        name=f'{seq+1:08x}'
        for offset in range(0,len(body),72):
            send('c',f'{dest}{name}{offset//72:04d}'+body[offset:offset+72])
        token=name+f'{len(body):05d}'
        if skip_commit:return token
        return send(dest,token,expect)
    original_hosts=hosts.read_bytes()
    token=batch('i','alpha.net\nbeta.net',skip_commit=True)
    send('x',token,'changed')
    send('i',token[:-1]+'0','changed')
    batch('i','ok.net\nbad;value.net','invalid')
    batch('i','ok.net\ntwo.net','conflict')
    batch('i','ok.net\none.net','duplicate')
    batch('i','ok.net\nok.net','duplicate')
    assert hosts.read_bytes()==original_hosts
    batch('i','alpha.net\nbad.net','rollback')
    assert hosts.read_bytes()==original_hosts
    many=[f'host{i}.example' for i in range(12)]
    calls=(root/'mock/actions').read_text()
    saved=batch('i','\n'.join(many))
    assert saved['include']==['one.net',*many] and hosts.read_bytes().startswith(original_hosts)
    assert (root/'mock/actions').read_text()==calls+'restart\n'
    assert batch('x','other.org\nanother.org')['exclude']==['two.net','other.org','another.org']
    exclude.write_bytes(b'two.net\n')
    send('b','excluded.net')
    send('e','excluded.net')
    assert exclude.read_text()=='two.net\n'
    assert send('m','auto')['mode']=='auto'
    assert 'NFQWS_EXTRA_ARGS="$MODE_AUTO"' in conf.read_text()
    stopped=send('t')
    assert not stopped['pid'] and not stopped['packets']
    assert send('s')['pid']=='222'
    send('r')
    init.unlink()
    classic=write('mock/opt/zapret/config','NFQWS_ENABLE=1\nMODE_FILTER=hostlist\nNFQWS_OPT="original"\n')
    write('mock/opt/zapret/ipset/zapret-hosts-user.txt','one.net\n')
    write('mock/opt/zapret/ipset/zapret-hosts-user-exclude.txt','')
    classic_init=write('mock/opt/zapret/init.d/sysv/zapret','#!/bin/sh\ncase "$1" in stop) rm -f mock/classic-up;; *)touch mock/classic-up;;esac\n')
    assert send('s')['pid']=='123'
    token='1-s-1-d-1-1-2-6'
    assert send('p','baseX'+token)['strategy']==token
    assert '--dpi-desync=fake,multidisorder' in classic.read_text()
    assert send('m','all')['mode']=='all'
    assert send('p',token+'Xbase')['strategy']=='base'
    assert 'ZapretUI begin' not in classic.read_text() and 'NFQWS_OPT="original"' in classic.read_text()
    send('a','second.com')
    assert 'MODE_FILTER=none' in classic.read_text()
    classic_init.unlink()
    send('r',expect='missing')
    write('mock/opt/share/zapretui/nfqws2.conf',conf.read_text())
    write('mock/opt/share/zapretui/lists/user.list','')
    write('mock/opt/share/zapretui/lists/exclude.list','')
    write('mock/opt/share/zapretui/launcher.sh','#!/bin/sh\ncase "$1" in stop) rm -f mock/tmp/zapretui/managed.pid;; *)echo 222 > mock/tmp/zapretui/managed.pid;;esac\n')
    cmdline.write_bytes(b'./mock/opt/share/zapretui/nfqws2\0--daemon\0')
    send('m','list')
    send('s',expect='empty')
    send('a','domain.net')
    s=send('s')
    assert s['pid']=='222' and s['resources']['managed']==1
    write('mock/opt/share/zapretui/lists/user.list','DOMAIN.NET\ndomain.net\n')
    send('d','domain.net',expect='lastdomain')
    cmdline.write_bytes(b'/opt/unrelated/nfqws2\0')
    assert not send('q')['pid']
    cmdline.write_bytes(b'./mock/opt/share/zapretui/nfqws2\0')
    run('uninstall')
    assert not (root/'mock/tmp/zapretui/managed.pid').exists()
    assert hooks.read_text()==original
    assert 'zapretui-tab' not in (root/'mock/tmp/menuTree.js').read_text()
    assert not data.exists()
    print('Backend OK: hooks, both engines, mode, lists, validation, counters, rollback, uninstall')

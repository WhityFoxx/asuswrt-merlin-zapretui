"""Assemble the private ARM runtime from a pinned, unexecuted Entware package."""
from pathlib import Path
from flowseal import service_fragment
import hashlib,io,tarfile,re
ROOT=Path(__file__).resolve().parent
IPK='nfqws2-keenetic_1.6.5_all_entware.ipk'
EXPECTED='a9ffbd7e86314d5a316a21d1ca718866296ee201104be4844d63af5606bdcf73'
HOME='/opt/share/zapretui'

def payload():
    b=(ROOT/'vendor'/IPK).read_bytes()
    if hashlib.sha256(b).hexdigest()!=EXPECTED:
        raise ValueError('The pinned nfqws2-keenetic package does not match the reviewed release')
    with tarfile.open(fileobj=io.BytesIO(b)) as archive:
        data=archive.extractfile('data.tar.gz').read()
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        def get(name):
            item=archive.getmember('./opt/'+name)
            assert item.isfile()
            return archive.extractfile(item).read()
        files={}
        for arch,machine in [('armv7',40),('aarch64',183)]:
            data=get('tmp/nfqws2_binary/nfqws2-'+arch)
            assert data[:4]==b'\x7fELF' and int.from_bytes(data[18:20],'little')==machine
            files['cpu/'+arch]=data
        for member in archive:
            if member.isfile() and re.fullmatch(r'./opt/etc/nfqws2/(lua|blobs)/[A-Za-z0-9._-]+',member.name):
                files['runtime/'+member.name.split('nfqws2/',1)[1]]=get(member.name[6:])
        init=get('etc/init.d/S51nfqws2').decode()
        config=get('etc/nfqws2/nfqws2.conf').decode()
    # Restrict the factory profile to hostname-filtered HTTP(S) and QUIC on the WAN.
    # Preserve the package's Lua and blob declarations, including on-disk gzip handling.
    config=config[:config.index('# HTTP(S) strategy')]+'''NFQWS_ARGS="--filter-tcp=80,443 --filter-l7=http,tls
--payload=http_req --lua-desync=multisplit:pos=1
--payload=tls_client_hello --lua-desync=multisplit:pos=1"
NFQWS_ARGS_QUIC="--filter-udp=443 --filter-l7=quic --payload=quic_initial --lua-desync=fake:blob=quic_initial:repeats=6"
NFQWS_ARGS_UDP=""
'''+config[config.index('# Working modes'):]
    config=config.replace('/opt/etc/nfqws2',HOME).replace('/opt/var/log/nfqws2',HOME+'/nfqws2')
    # Keep the automatic list without a separate, unbounded log of learned hosts.
    config=config.replace(' --hostlist-auto-debug='+HOME+'/nfqws2.log','')
    for key,value in dict(ISP_INTERFACE='"auto"',IPV6_ENABLED='0',TCP_PORTS='80,443',UDP_PORTS='443',
                          NFQWS_ARGS_IPSET='""',NFQWS_EXTRA_ARGS='"$MODE_LIST"').items():
        config,count=re.subn('^'+key+'=.*$',key+'='+value,config,flags=re.M)
        assert count==1
    init=init.replace('/opt/usr/bin/nfqws2',HOME+'/nfqws2').replace('/opt/etc/nfqws2',HOME)
    init=init.replace('/opt/var/run/nfqws2','/tmp/zapretui/managed')
    for name in ('out','post','pre','nat'):
        init=init.replace('"nfqws_'+name+'"','"zui_'+name+'"')
    # No Keenetic-wide TCP checksum / liberal mode changes.
    init='\n'.join(line for line in init.splitlines() if not line.startswith((
        '  sysctl -w net.netfilter.nf_conntrack_checksum','  sysctl -w net.netfilter.nf_conntrack_tcp_be_liberal')))+'\n'
    # Keep ip6tables untouched for IPv4-only mode. Avoid shell reading an untrusted runtime override.
    init=init.replace('    _firewall_stop ip6tables\n  else','    return 0\n  else')
    init=init.replace('  _firewall_stop ip6tables\n)', '  if [ "$IPV6_ENABLED" = 1 ]; then _firewall_stop ip6tables; fi\n)')
    # Older firmware iptables builds do not implement -w. Select the flag in the launcher.
    init=init.replace(' -w -t ', ' $ZUI_WAIT -t ')
    # Reserve a private staging directory alongside the run file, even on smaller BusyBox builds.
    init=init.replace('  tmp=$(mktemp "$RUNFILE.XXXXXX") || return 1',
                      '  local scratch="$RUNFILE.$$"\n  mkdir "$scratch" || return 1\n  tmp="$scratch/config"')
    init=init.replace('      rm -f "$tmp"\n      return 1\n    }',
                      '      rm -f "$tmp"\n      rmdir "$scratch"\n      return 1\n    }\n  rmdir "$scratch"')
    assert 'mktemp' not in init and init.count('rmdir "$scratch"')==2
    # Keep selection local to argument generation and fail closed on a bad profile.
    init=init.replace('_startup_args() {',service_fragment()+'''
_startup_args() {
  if [ -n "$ZUI_ALT" ];then fs_select || return 1;fi''')
    init=init.replace('  if ! $NFQWS_BIN --daemon --pidfile=$PIDFILE "$identity" $(_startup_args); then',
                      '''  local startup
  startup=$(_startup_args) || { echo 'Cannot load packet profile' >&2;return 1; }
  if ! $NFQWS_BIN --daemon --pidfile=$PIDFILE "$identity" $startup; then''')
    assert init.count('startup=$(_startup_args)')==1 and init.count('fs_select ||')==1
    files['runtime/nfqws2.conf']=config.encode()
    files['runtime/service.sh']=init.encode()
    for name in ('auto','user','exclude','ipset','ipset_exclude'):
        files['runtime/lists/'+name+'.list']=b''
    files['runtime/LICENSE-nfqws2-keenetic.txt']=(ROOT/'vendor'/'LICENSE-nfqws2-keenetic.txt').read_bytes()
    files['runtime/launcher.sh']=(ROOT/'src/launcher.sh').read_text().encode()
    files['runtime/version']=b'1.6.5\n'
    return files

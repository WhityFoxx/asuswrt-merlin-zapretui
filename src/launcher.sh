#!/bin/sh
# ZapretUI Classic. Do not source config or run user-supplied shell code.
set -uf
export PATH=/sbin:/bin:/usr/sbin:/usr/bin:/opt/bin:/opt/sbin LC_ALL=C
umask 077
D=/opt/share/zapretui
R=/tmp/zapretui
F=$D/nfqws.conf
P=$R/classic.pid
Q=/proc/net/netfilter/nfnetlink_queue
# Forwarded packets on some Merlin routers already have bit 0x40000000.
# Use the same dedicated bit for nfqws output and the requeue guard.
DESYNC_MARK=0x20000000
die(){ echo "$*" >&2; exit 1; }
add(){
  if [ -n "$args" ];then args="$args --new";fi
  args="$args $1"
}
# FLOW
ip_count(){
  [ -f "$1" ] && [ ! -L "$1" ] || return 1
  awk -v op=check -f "$D/ipset.awk" "$1"
}
web_rules(){
  case "$code" in
    f*) add "--filter-tcp=$tcp $1 $web";add "--filter-udp=443 $2 $quic";;
    base) add "--filter-tcp=80,443 --dpi-desync=multisplit --dpi-desync-split-pos=1 $1";;
    1-*) generated=$(awk -v op=args -v hosts="$1" -v plain="$2" -f "$D/strategy.awk" "$F") || die 'Invalid options'
         add "$generated";;
  esac
}
game_rules(){
  ranges=$(awk -v effective=1 -v profile="$code" -v ips="$ipcount" -f "$D/game.awk" "$D/game.conf") || die 'Invalid Game Filter'
  read -r game_scope game_t game_u <<EOF
$ranges
EOF
  [ "$game_t:$game_u" != "-:-" ] || return 0
  case "$code" in f*) :;; *) fs_load f14 || die 'Missing General game rules';; esac
  game_filters="--ipset-exclude-ip=0.0.0.0/8,10.0.0.0/8,127.0.0.0/8,172.16.0.0/12,192.168.0.0/16,169.254.0.0/16,224.0.0.0/4,100.64.0.0/10 $ipblock"
  if [ "$game_scope" = ipset ];then game_filters="--ipset=$D/lists/ipinclude.list $game_filters";fi
  if [ "$game_t" != - ];then add "--filter-tcp=$game_t $game_filters $game_tcp";fi
  if [ "$game_u" != - ];then add "--filter-udp=$game_u $game_filters $game_udp";fi
}
options(){
  mode=$(sed -n 's/^MODE_FILTER=//p' "$F")
  wan=$(sed -n 's/^ISP_INTERFACE=//p' "$F")
  case "$wan" in ''|*[!A-Za-z0-9_.-]*|lo|br*|tun*|tap*|wg*) die 'Invalid WAN';;esac
  args=
  ipcount=$(ip_count "$D/lists/ipinclude.list") || die 'Invalid included IPSet'
  blockcount=$(ip_count "$D/lists/ipexclude.list") || die 'Invalid excluded IPSet'
  ipblock=
  exclude="--hostlist-exclude=$D/lists/exclude.list"
  if [ "$blockcount" -gt 0 ];then
    ipblock="--ipset-exclude=$D/lists/ipexclude.list"
    exclude="$exclude $ipblock"
  fi
  plain="--hostlist=$D/lists/user.list $exclude"
  hosts=$plain
  case "$mode" in
    hostlist) :;;
    autohostlist) hosts="$plain --hostlist-auto=$D/lists/auto.list";plain="$plain --hostlist=$D/lists/auto.list";;
    none) plain=$exclude;hosts=$exclude;;
    *) die 'Invalid mode';;
  esac
  tcp=80,443;udp=443
  code=$(awk -v op=read -f "$D/strategy.awk" "$F") || die 'Invalid strategy'
  case "$code" in
    f*) ZUI_ALT=$code
        case "$code" in *d) tcp=$tcp,2053,2083,2087,2096,8443;udp=$udp,19294:19344,50000:50100;;esac
        fs_profile || die 'Invalid Flowseal profile';;
    base|1-*-0) udp=;;
    1-*) :;;
    *) die 'Unknown profile';;
  esac
  # Alternative web profiles implement IP OR host. Combining both include
  # flags in one profile would require a match in both lists.
  hasdomains=0
  if grep -Eq '^\^?[A-Za-z0-9.-]+[[:space:]]?$' "$D/lists/user.list";then hasdomains=1;fi
  if [ "$mode" != none ] && [ "$ipcount" -gt 0 ];then
    ipfilter="--ipset=$D/lists/ipinclude.list $exclude"
    web_rules "$ipfilter" "$ipfilter"
    if [ "$mode" = hostlist ] && [ "$hasdomains" = 0 ];then game_rules;return 0;fi
  fi
  web_rules "$hosts" "$plain"
  game_rules
}
ipt(){ iptables $waitarg -t mangle "$@"; }
queued(){ awk '$1==300{ok=1} END{exit !ok}' "$Q"; }
live(){
  pid=$(cat "$P" 2>/dev/null)
  case "$pid" in ''|*[!0-9]*) return 1;;esac
  [ "$(readlink "/proc/$pid/exe" 2>/dev/null)" = "$(readlink -f "$D/nfqws")" ]
}
detach(){
  rc=0
  for pair in POSTROUTING:zuc_post INPUT:zuc_pre FORWARD:zuc_pre;do
    parent=${pair%:*};child=${pair#*:}
    if ipt -C "$parent" -j "$child" 2>/dev/null;then ipt -D "$parent" -j "$child" || rc=1;fi
  done
  for chain in zuc_post zuc_pre;do
    if ipt -nL "$chain" >/dev/null 2>&1;then ipt -F "$chain" && ipt -X "$chain" || rc=1;fi
  done
  return "$rc"
}
game_attach(){
  [ "$game_t:$game_u" != "-:-" ] || return 0
  # Only the main LAN. Do not send the router's own upstream sockets to
  # the additional game queues. Use separate disjoint port ranges.
  lan_ip=$(nvram get lan_ipaddr)
  lan_mask=$(nvram get lan_netmask)
  for field in "$lan_ip" "$lan_mask";do
    printf '%s\n' "$field" | awk -F. 'NF!=4{exit 1}{for(i=1;i<=4;i++)if($i!~/^[0-9]+$/ || $i+0>255)exit 1}END{if(NR!=1)exit 1}' || return 1
  done
  [ "$lan_mask" != 0.0.0.0 ] || return 1
  lan="$lan_ip/$lan_mask"
  ipt -A zuc_post -o "$wan" -s "$lan_ip" -j RETURN || return 1
  ipt -A zuc_pre -i "$wan" -d "$lan_ip" -j RETURN || return 1
  for proto in tcp udp;do
    case "$proto" in tcp) list=$game_t;; udp) list=$game_u;;esac
    [ "$list" != - ] || continue
    for span in $(printf '%s' "$list" | tr ',-' ' :');do
      ipt -A zuc_post -s "$lan" -o "$wan" -p "$proto" --dport "$span" -m mark ! --mark "$DESYNC_MARK/$DESYNC_MARK" -m connbytes --connbytes 1:6 --connbytes-dir original --connbytes-mode packets -j NFQUEUE --queue-num 300 --queue-bypass || return 1
      ipt -A zuc_pre -d "$lan" -i "$wan" -p "$proto" --sport "$span" -m connbytes --connbytes 1:6 --connbytes-dir reply --connbytes-mode packets -j NFQUEUE --queue-num 300 --queue-bypass || return 1
    done
  done
}
attach(){
  ipt -N zuc_post && ipt -N zuc_pre || return 1
  for proto in tcp udp;do
    if [ "$proto" = tcp ];then ports=$tcp;limit=64;else ports=$udp;limit=15;fi
    [ -n "$ports" ] || continue
    ipt -A zuc_post -o "$wan" -p "$proto" -m multiport --dports "$ports" -m mark ! --mark "$DESYNC_MARK/$DESYNC_MARK" -m connbytes --connbytes 1:$limit --connbytes-dir original --connbytes-mode packets -j NFQUEUE --queue-num 300 --queue-bypass || return 1
    ipt -A zuc_pre -i "$wan" -p "$proto" -m multiport --sports "$ports" -m connbytes --connbytes 1:15 --connbytes-dir reply --connbytes-mode packets -j NFQUEUE --queue-num 300 --queue-bypass || return 1
  done
  game_attach || return 1
  ipt -A POSTROUTING -j zuc_post && ipt -A FORWARD -j zuc_pre && ipt -A INPUT -j zuc_pre
}
stop(){
  if [ -f "$R/classic.rules" ];then
    detach || return 1
    rm -f "$R/classic.rules"
  fi
  if live;then
    kill -TERM "$pid" || return 1
    for i in 1 2 3 4 5; do live || break;sleep 1;done
    if live;then return 1;fi
  fi
  rm -f "$P"
}
verify(){
  options
  "$D/nfqws" --dry-run --qnum=300 $args || die 'nfqws rejected the strategy'
}
healthy(){
  live && queued && [ -f "$R/classic.rules" ] &&
    ipt -C POSTROUTING -j zuc_post && ipt -C FORWARD -j zuc_pre && ipt -C INPUT -j zuc_pre
}
start(){
  if live;then healthy && return 0;die 'Use Restart to repair service';fi
  if [ ! -r "$Q" ];then modprobe nfnetlink_queue 2>/dev/null || :;fi
  [ -r "$Q" ] || die 'NFQUEUE is unavailable'
  if queued || pidof nfqws2 >/dev/null 2>&1 || pidof nfqws >/dev/null 2>&1;then die 'Queue or engine already active';fi
  verify
  [ -d "/sys/class/net/$wan" ] || die 'WAN not present'
  if [ "$mode:$hasdomains:$ipcount" = hostlist:0:0 ];then die 'Add an included domain or IP';fi
  if [ -r /proc/sys/net/netfilter/nf_conntrack_acct ] && [ "$(cat /proc/sys/net/netfilter/nf_conntrack_acct)" = 0 ];then
    echo 1 > /proc/sys/net/netfilter/nf_conntrack_acct || die 'Cannot enable conntrack accounting'
  fi
  stop || die 'Stale rules could not be removed'
  for chain in zuc_post zuc_pre;do
    if ipt -nL "$chain" >/dev/null 2>&1;then die "Chain $chain already exists";fi
  done
  "$D/nfqws" --daemon --pidfile="$P" --uid=65534:65534 --qnum=300 --dpi-desync-fwmark="$DESYNC_MARK" $args || die 'nfqws start failed'
  for i in 1 2 3;do sleep 1;live && queued && break;done
  if live && queued && touch "$R/classic.rules" && attach;then
    echo "Zapret Classic running, PID $pid, WAN $wan, queue 300"
  else
    stop || echo 'Check Classic service cleanup' >&2
    die 'Engine or firewall startup failed'
  fi
}
mkdir -p "$R" || exit 1
waitarg=
case "${1:-}" in
  check) verify;exit 0;;
  status) healthy;exit $?;;
  start|stop|restart) :;;
  *) die 'Use check, status, start, stop or restart';;
esac
if iptables -w -t mangle -nL POSTROUTING >/dev/null 2>&1;then waitarg=-w;fi
ipt -nL POSTROUTING >/dev/null || die 'No mangle support'
mkdir "$R/classic.lock" || die 'Classic service is busy'
trap 'rmdir "$R/classic.lock"' EXIT
trap 'exit 1' INT TERM HUP
case "$1" in
  start) start;;
  stop) stop;;
  restart) verify;stop && start;;
esac

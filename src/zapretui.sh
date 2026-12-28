#!/bin/sh
# ZapretUI for Asuswrt-Merlin. No downloader or listener.
set -u
export LC_ALL=C
export PATH=/sbin:/bin:/usr/sbin:/usr/bin:/opt/bin:/opt/sbin
umask 077
# PORTABLE
APP=/jffs/addons/zapretui
WEB=/www/user
DATA=$WEB/zapretui
RUN=/tmp/zapretui
PRIVATE=/opt/share/zapretui
INIT=$PRIVATE/launcher.sh
CONF=$PRIVATE/nfqws.conf
GAME=$PRIVATE/game.conf
INCLUDE=$PRIVATE/lists/user.list
EXCLUDE=$PRIVATE/lists/exclude.list
IPIN=$PRIVATE/lists/ipinclude.list
IPOUT=$PRIVATE/lists/ipexclude.list
V2DAT=/opt/share/xrayui/v2dat
GEOIP=/opt/sbin/geoip.dat
has_domains(){ grep -Eq '^\^?[A-Za-z0-9.-]+[[:space:]]?$' "$INCLUDE"; }
has_ips(){ grep -Eq '^[0-9]' "$IPIN"; }
PIDFILE=$RUN/classic.pid
MANAGED=0
FLOW=0
SCRIPTS=/jffs/scripts
TREE=/www/require/modules/menuTree.js
CACHE=/tmp/menuTree.js
ENGINE=missing
MODE=custom
QUEUE=300
PID=
RESULT=ok
say() { printf '%s\n' "$*" >&2; }
fail() { say "$*"; exit 1; }

# Only read known scalar settings. Never source the installed configuration.
setting() {
  awk -v key="$1" 'index($0,key "=")==1 {v=substr($0,length(key)+2);gsub(/["\047\r]/,"",v)} END{print v}' "$CONF" 2>/dev/null
}
detect() {
  [ -f "$CONF" ] && [ -x "$PRIVATE/nfqws" ] && [ -x "$INIT" ] || return 0
  MANAGED=1
  ENGINE=classic
  FLOW=1
  case "$(setting MODE_FILTER)" in
    hostlist) MODE=list;; autohostlist) MODE=auto;; none) MODE=all;;
  esac
}
running() {
  PID=$(cat "$PIDFILE" 2>/dev/null)
  case "$PID" in ''|*[!0-9]*) PID=; return 1;; esac
  [ "$(readlink "/proc/$PID/exe" 2>/dev/null)" = "$(readlink -f "$PRIVATE/nfqws")" ] || PID=
  [ -n "$PID" ]
}
# The compiled strategy generator never consumes raw command-line options.
strategy() {
  awk -v engine="$ENGINE" -v available="$FLOW" -v op="$1" -v requested="$2" '
# STRATEGY_AWK
  ' "$3"
}
setstrategy() {
  prepare "$CONF" || return
  strategy apply "$ARG" "$work/old" > "$work/new"
  case "$?" in
    0) :;; 2) RESULT=invalid;return;; 3) RESULT=unsupported;return;;
    4) RESULT=changed;return;; *) RESULT=write;return;;
  esac
  [ -s "$work/new" ] && sh -n "$work/new" 2>/dev/null || { RESULT=unsupported;return; }
  commit
}
# No generic file reader. Only publish domain lines, never comments, secrets or raw config.
domains() {
  [ -f "$1" ] && [ ! -L "$1" ] || return 0
  # Selection bits refer to exactly the rows emitted by this function.
  case "$1" in "$IPIN"|"$IPOUT"|"$IPIN".zui.*/old|"$IPOUT".zui.*/old) is_ip=1;;*) is_ip=0;;esac
  if [ "$1" = "$RUN/geo.add" ];then is_ip=$ip_geo;fi
  awk -v ip="$is_ip" -v bits="${2:-}" -v expected="${3:-0}" -v lf="${4:-0}" -v guard="${5:-}" '
    BEGIN {weight[0]=1;weight[1]=2;weight[2]=4;weight[3]=8}
    NR>5000 {if(bits!="")too_big=1;exit}
    {
      name=$0;sub(/\r$/,"",name)
      if(ip && name~/\/32$/)sub(/\/32$/,"",name)
      if(ip ? (name~/^[0-9.]+(\/[0-9]+)?$/ && length(name)<=18) : (name~/^\^?[A-Za-z0-9.-]+$/ && length(name)<=254)){
        if(bits==""){printf "%s\"%s\"",sep,tolower(name);sep=",";next}
        digit=index("0123456789abcdef",substr(bits,2+int(n/4),1))-1
        selected=(bits=="all" || int(digit/weight[n%4])%2==1)
        n++
        if(selected){removed++;next}
      }
      if(bits!="")printf "%s%s",$0,(NR<=lf?"\n":"")
    }
    END {
      if(bits!=""){
        if(too_big)exit 5
        if(removed!=expected || (bits!="all" && (length(bits)!=1+int((n+3)/4) || (n%4 && digit>=weight[n%4]))))exit 2
        if(guard=="keep" && removed==n)exit 3
        if(guard=="stop" && removed!=n)exit 2
      }
    }' "$1"
}
publish_list() {
  revision=
  if domains "$2" > "$RUN/rows";then
    revision=$(digest_file "$RUN/rows") || revision=
  fi
  printf ',"%s":[' "$1"
  cat "$RUN/rows"
  printf '],"%sRevision":"%s"' "$1" "$revision"
  rm -f "$RUN/rows"
}
clean() { tr -cd 'A-Za-z0-9_,.:-' | cut -c1-160; }
rss() {
  sum=0
  for num in "$@"; do
    case "$num" in ''|*[!0-9]*) continue;;esac
    value=$(awk '/^VmRSS:/ {print $2}' "/proc/$num/status" 2>/dev/null)
    sum=$((sum + ${value:-0}))
  done
  echo "$sum"
}
resources() {
  running || :
  ram=$(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} /^SwapTotal:/ {s=$2} /^SwapFree:/ {f=$2}
    END {printf "\"total\":%d,\"available\":%d,\"swap\":%d,\"swapUsed\":%d",t,a,s,s-f}' /proc/meminfo 2>/dev/null)
  [ -n "$ram" ] || ram='"total":0,"available":0,"swap":0,"swapUsed":0'
  space=$(df -k /opt 2>/dev/null | awk 'END{if(NF>=4)print $(NF-2)}' | tr -cd '0-9')
  flash=$(df -k /jffs 2>/dev/null | awk 'END{if(NF>=4)print $(NF-2)}' | tr -cd '0-9')
  footprint=0
  if [ "$MANAGED" = 1 ];then footprint=$(du -sk "$PRIVATE" 2>/dev/null | awk '{print $1}');fi
  printf '{%s,"zapret":%s,"xray":%s,"optFree":%s,"jffsFree":%s,"footprint":%s,"managed":%s}' \
    "$ram" "$(rss "$PID")" "$(rss $(pidof xray 2>/dev/null))" "${space:-0}" "${flash:-0}" "${footprint:-0}" "$MANAGED"
}
publish() {
  running || :
  packets=; drops=; backlog=
  if [ -n "$PID" ] && [ -r /proc/net/netfilter/nfnetlink_queue ]; then
    stats=$(awk -v q="$QUEUE" '$1==q && NF>=8 {print $8,$6+$7,$3;exit}' /proc/net/netfilter/nfnetlink_queue)
    if [ -n "$stats" ]; then
      read -r packets drops backlog <<EOF
$stats
EOF
    fi
  fi
  tcp=; udp=; wan=
  if [ "$ENGINE" = classic ];then
    wan=$(setting ISP_INTERFACE | clean)
    tcp=80,443;udp=443
    case "$(strategy read '' "$CONF")" in
      f*d) tcp=$tcp,2053,2083,2087,2096,8443;udp=$udp,19294:19344,50000:50100;;
      base|1-*-0) udp=;;
    esac
  fi
  last=none; last_result=unknown
  if [ -f "$RUN/last" ]; then read -r last last_result < "$RUN/last" || :;fi
  case "$last" in ''|*[!0-9a-f]*) last=none;;esac
  case "$last_result" in ''|*[!a-z]*) last_result=unknown;;esac
  {
    printf '{"id":"%s","last":"%s","lastResult":"%s","result":"%s","engine":"%s","mode":"%s","pid":"%s",' "$ID" "$last" "$last_result" "$RESULT" "$ENGINE" "$MODE" "$PID"
    printf '"model":"%s","wan":"%s","tcp":"%s","udp":"%s",' "$(nvram get productid | clean)" "$wan" "$tcp" "$udp"
    printf '"stamp":%s,"queue":"%s","packets":"%s","drops":"%s","backlog":"%s",' "$(date +%s)" "$QUEUE" "$packets" "$drops" "$backlog"
    profile=unavailable
    if [ "$ENGINE" != missing ]; then profile=$(strategy read '' "$CONF") || profile=unavailable;fi
    printf '"strategy":"%s","flow":%s,' "$profile" "$FLOW"
    game=;effective=
    if [ "$MANAGED" = 1 ] && [ -f "$GAME" ] && [ ! -L "$GAME" ];then
      game=$(awk -f "$PRIVATE/game.awk" "$GAME") || game=
      ips=0;has_ips && ips=1
      effective=$(awk -v effective=1 -v profile="$profile" -v ips="$ips" -f "$PRIVATE/game.awk" "$GAME") || effective=
    fi
    printf '"game":"%s","gameEffective":"%s",' "$game" "$effective"
    printf '"resources":';resources
    publish_list include "$INCLUDE"
    publish_list exclude "$EXCLUDE"
    publish_list ipinclude "$IPIN"
    publish_list ipexclude "$IPOUT"
    printf ',"history":['
    if [ -f "$RUN/history" ]; then
      tail -n 12 "$RUN/history" | awk '/^[0-9]+ [a-z]+ [a-z]+$/ {printf "%s[\"%s\",\"%s\",\"%s\"]",s,$1,$2,$3;s=","}'
    fi
    printf ']}\n'
  } > "$DATA/state.new" && chmod 644 "$DATA/state.new" && mv -f "$DATA/state.new" "$DATA/state.json"
}
service() {
  action=$1
  "$INIT" "$action" > "$RUN/service.log" 2>&1 || return 1
  tries=0
  while [ "$tries" -lt 6 ]; do
    if running; then [ "$action" != stop ] && return 0
    else [ "$action" != stop ] || return 0; fi
    tries=$((tries+1))
    sleep 1
  done
  return 1
}
# One file per operation. Keep its ownership and permissions, then swap atomically.
prepare() {
  target=$1
  [ -f "$target" ] && [ ! -L "$target" ] && [ -w "$target" ] || { RESULT=readonly; return 1; }
  [ "$(wc -c < "$target")" -le 1048576 ] || { RESULT=large; return 1; }
  work=$(private_dir "$target.zui") || { RESULT=write; return 1; }
  cp -p "$target" "$work/new" && cp -p "$target" "$work/old" || { RESULT=write; return 1; }
}
commit() {
  if ! cmp -s "$target" "$work/old" 2>/dev/null;then
    previous=$(digest_file "$work/old") && [ -n "$previous" ] && [ "$previous" = "$(digest_file "$target")" ] || { RESULT=changed;return; }
  fi
  mv -f "$work/old" "$target.zui-backup" && mv -f "$work/new" "$target" || { RESULT=write; return; }
  if [ "$was" = yes ] && ! service "${1:-restart}"; then
    if mv -f "$target.zui-backup" "$target" && service restart; then RESULT=rollback
    else RESULT=recovery; fi
  fi
}
setmode() {
  [ "$MODE" != custom ] || { RESULT=custom; return; }
  case "$ARG" in list|auto|all) :;; *) RESULT=invalid;return;; esac
  [ "$MODE" != "$ARG" ] || return 0
  key=MODE_FILTER
  case "$ARG" in list) val=hostlist;; auto) val=autohostlist;; all) val=none;; esac
  [ "$(grep -c "^$key=" "$CONF")" = 1 ] || { RESULT=custom;return; }
  prepare "$CONF" || return
  awk -v k="$key=" -v v="$val" 'index($0,k)==1 {$0=k v} {print}' "$work/old" > "$work/new" || { RESULT=write;return; }
  commit
  MODE=custom
  detect
}
contains_host() {
  awk -v h="$host" '{sub(/\r$/,"");if(tolower($0)==h){found=1;exit}} END{exit !found}' "$1"
}
# One bounded RAM buffer. Chunks fit the existing 94-character event limit.
# Only a matching job, destination and exact byte offset may append or commit.
receive_part() {
  printf '%s\n' "$ARG" | grep -Eq '^[ixjyh][0-9a-f]{8}[0-9]{4}[A-Za-z0-9_-]{1,72}$' || { RESULT=invalid;return; }
  job=$(printf '%s' "$ARG" | cut -c1-9)
  # BusyBox awk may treat zero-padded strings such as 0010 as octal.
  offset=$(printf '%s' "$ARG" | awk '{n=substr($0,10,4);sub(/^0+/,"",n);print (n+0)*72}')
  part=$(printf '%s' "$ARG" | cut -c14-)
  [ "$offset" -lt 21846 ] || { RESULT=large;return; }
  if [ "$offset" = 0 ];then
    printf '%s%s' "$job" "$part" > "$RUN/upload" || RESULT=write
  else
    [ -f "$RUN/upload" ] && [ "$(wc -c < "$RUN/upload")" -eq $((offset+9)) ] &&
      [ "$(cut -c1-9 "$RUN/upload")" = "$job" ] || { RESULT=changed;return; }
    printf '%s' "$part" >> "$RUN/upload" || RESULT=write
  fi
}
decode_batch() {
  printf '%s\n' "$ARG" | grep -Eq '^[0-9a-f]{8}[0-9]{5}$' || { RESULT=invalid;return 1; }
  job=$dest$(printf '%s' "$ARG" | cut -c1-8)
  size=$(printf '%s' "$ARG" | cut -c9-)
  raw=$(cat "$RUN/upload" 2>/dev/null) || { RESULT=changed;return 1; }
  case "$raw" in "$job"*) :;; *) RESULT=changed;return 1;;esac
  rm -f "$RUN/upload" || { RESULT=write;return 1; }
  encoded=$(printf '%s' "${raw#"$job"}" | tr '_-' '/+')
  [ "$(printf '%05d' "${#encoded}")" = "$size" ] || { RESULT=changed;return 1; }
  case $((${#encoded}%4)) in 2) encoded="$encoded==";;3) encoded="$encoded=";;1) RESULT=invalid;return 1;;esac
  hosts=$(printf '%s' "$encoded" | openssl base64 -d -A 2>/dev/null) || { RESULT=invalid;return 1; }
  [ -n "$hosts" ] && [ "$(printf '%s' "$hosts" | openssl base64 -A)" = "$encoded" ] || { RESULT=invalid;return 1; }
  return 0
}
# The receipt binds one staged import to both original files and its destination.
# All paths below are fixed, including for untrusted geosite tags.
geo_paths() {
  ip_geo=0
  case "$ARG" in
    i*) file=$INCLUDE;other=$EXCLUDE;dest=i;;
    x*) file=$EXCLUDE;other=$INCLUDE;dest=x;;
    j*|y*)
      [ "$OP" != longdel ] || { RESULT=invalid;return 1; }
      ip_geo=1
      case "$ARG" in j*) file=$IPIN;other=$IPOUT;dest=j;;y*) file=$IPOUT;other=$IPIN;dest=y;;esac;;
    *) RESULT=invalid;return 1;;
  esac
  ARG=${ARG#?}
  for path in "$file" "$other";do
    [ -f "$path" ] && [ ! -L "$path" ] && [ -r "$path" ] || { RESULT=readonly;return 1; }
    [ "$(wc -c < "$path")" -le 1048576 ] || { RESULT=large;return 1; }
  done
}
geo_receipt() {
  for path in "$file" "$other" "$RUN/geo.add";do
    digest=$(digest_file "$path") && [ "${#digest}" = 64 ] || return 1
    printf '%s\n' "$digest"
  done
}
# Only read the four IPv4 sets defined by XrayUI. No restore or edits.
xray_sets() {
  if [ -x "$V2DAT" ] && [ -s "$GEOIP" ];then
    "$V2DAT" unpack geoip -p -t "$GEOIP" 2>/dev/null | awk '
      {t=tolower($0)}
      length(t)<=63 && t~/^[a-z0-9][a-z0-9.!_-]*$/ && t!~/^xrayui_/ {print "ipset:" t}'
  fi
  ipset list -n 2>/dev/null | awk '/^XRAYUI_(PROXY|BYPASS)4(_NET)?$/ {print "ipset:" $0}'
}
xray_stream() {
  set --
  for tag in $tags;do
    case "$tag" in
      xrayui_proxy4|xrayui_bypass4|xrayui_proxy4_net|xrayui_bypass4_net)
        name=$(printf '%s' "$tag" | tr a-z A-Z)
        ipset save "$name" 2>/dev/null || return 1;;
      xrayui_*) return 1;;
      *) set -- "$@" -f "$tag";;
    esac
  done
  if [ "$#" -gt 0 ];then
    [ -x "$V2DAT" ] && [ -s "$GEOIP" ] || return 1
    "$V2DAT" unpack geoip -p "$@" "$GEOIP" 2>/dev/null || return 1
  fi
  echo '@complete'
}
xray_preview() {
  printf '%s\n' "$hosts" > "$RUN/geo.request" || return 8
  tags=$(awk '
    NR>256 {exit 5}
    /^(ipset|geoip):/ {
      sub(/^[^:]+:/,"")
      if(length>63 || !/^[a-z0-9][a-z0-9.!_-]*$/)exit 2
      if(!seen[$0]++)print
    }' "$RUN/geo.request") || return "$?"
  [ -n "$tags" ] || return 2
  xray_stream | awk -v stats="$RUN/geo.stats" -f "$PRIVATE/xrayip.awk" "$other" "$file" "$RUN/geo.request" - > "$RUN/geo.add"
}
geo_preview() {
  geo_paths && decode_batch || return
  rm -f "$RUN/geo.receipt" "$RUN/geo.stats"
  if [ "$ip_geo" = 1 ];then
    xray_preview
  else
  [ -f "$PRIVATE/geosite.txt" ] && [ ! -L "$PRIVATE/geosite.txt" ] || { RESULT=catalog;return; }
  printf '%s\n' "$hosts" | awk -v stats="$RUN/geo.stats" '
# GEOSITE_AWK
  ' - "$other" "$file" "$PRIVATE/geosite.txt" > "$RUN/geo.add"
  fi
  case "$?" in
    0) :;;2) RESULT=invalid;return;;5) RESULT=large;return;;
    9) RESULT=xraymissing;return;;
    6) RESULT=unknownsite;return;;7) RESULT=catalog;return;;*) RESULT=write;return;;
  esac
  read -r count duplicates conflicts skipped < "$RUN/geo.stats" || { RESULT=write;return; }
  [ "$count" = "$(wc -l < "$RUN/geo.add" | tr -d ' ')" ] || { RESULT=write;return; }
  if [ "$count" -gt 0 ];then
    { echo "$job";geo_receipt; } > "$RUN/geo.receipt" || { RESULT=write;return; }
  fi
}
geo_commit() {
  geo_paths || return
  printf '%s\n' "$ARG" | grep -Eq '^[0-9a-f]{8}$' || { RESULT=invalid;return; }
  prepare "$file" || return
  receipt=$(geo_receipt) && [ "$(cat "$RUN/geo.receipt" 2>/dev/null)" = "$dest$ARG
$receipt" ] && [ -s "$RUN/geo.add" ] || { RESULT=changed;return; }
  rm -f "$RUN/geo.receipt" || { RESULT=write;return; }
  # Keep old bytes (comments, flags, CRLF) and terminate a missing final newline.
  if [ -s "$work/new" ] && [ "$(wc -l < "$work/new")" -lt "$(awk 'END{print NR+0}' "$work/new")" ];then
    printf '\n' >> "$work/new" || { RESULT=write;return; }
  fi
  cat "$RUN/geo.add" >> "$work/new" || { RESULT=write;return; }
  [ "$(wc -c < "$work/new")" -le 1048576 ] || { RESULT=large;return; }
  rm -f "$RUN/geo.add" "$RUN/geo.stats" "$DATA/upload.json"
  commit
}
remove_many() {
  case "$ARG" in
    i*) dest=i; file=$INCLUDE;;
    x*) dest=x; file=$EXCLUDE;;
    j*) dest=j; file=$IPIN;;
    y*) dest=y; file=$IPOUT;;
    *) RESULT=invalid;return;;
  esac
  ARG=${ARG#?}
  decode_batch || return
  # A single snapshot, expected count, explicit stop consent and index bitmap.
  [ "${#hosts}" -le 1323 ] && [ "$(printf '%s' "$hosts" | wc -l)" -eq 0 ] &&
    printf '%s\n' "$hosts" | grep -Eq '^[0-9a-f]{64}:[1-9][0-9]{0,3}:[ns]:(all|x[0-9a-f]+)$' || { RESULT=invalid;return; }
  IFS=: read -r revision count consent bits <<EOF
$hosts
EOF
  prepare "$file" || return
  domains "$work/old" > "$RUN/rows" && actual=$(digest_file "$RUN/rows") || { RESULT=write;return; }
  rm -f "$RUN/rows"
  [ "$actual" = "$revision" ] || { RESULT=changed;return; }
  action=restart;guard=
  if [ "$MODE:$was" = list:yes ] && { { [ "$dest" = i ] && ! has_ips; } || { [ "$dest" = j ] && ! has_domains; }; };then
    guard=keep
    if [ "$consent" = s ];then guard=stop;action=stop;fi
  elif [ "$consent" = s ];then RESULT=changed;return;fi
  domains "$work/old" "$bits" "$count" "$(wc -l < "$work/old")" "$guard" > "$work/new"
  case "$?" in
    0) :;;2) RESULT=invalid;return;;3) RESULT=lastdomain;return;;
    5) RESULT=large;return;;*) RESULT=write;return;;
  esac
  commit "$action"
}
add_many() {
  case "$OP" in
    include) dest=i; file=$INCLUDE;other=$EXCLUDE;;
    exclude) dest=x; file=$EXCLUDE;other=$INCLUDE;;
    ipinclude) dest=j; file=$IPIN;other=$IPOUT;;
    ipexclude) dest=y; file=$IPOUT;other=$IPIN;;
  esac
  decode_batch || return
  [ -f "$other" ] && [ ! -L "$other" ] && [ -r "$other" ] || { RESULT=readonly;return; }
  prepare "$file" || return
  # Validate the entire batch again against both live files before swapping.
  if [ "$dest" = j ] || [ "$dest" = y ];then
    printf '%s\n' "$hosts" | awk -v op=add -f "$PRIVATE/ipset.awk" - "$other" "$work/old" > "$work/new"
  else
  printf '%s\n' "$hosts" | awk -F. '
    FILENAME=="-" {
      if(FNR>256)exit 5
      saved=$0;sub(/^\^/,"")
      if(NF<2 || length>253 || /[^a-z0-9.-]/)exit 2
      for(i=1;i<=NF;i++)if($i=="" || length($i)>63 || $i~/^-|-$/)exit 2
      if(saved in pending)exit 3
      pending[saved]=1; add[++n]=saved; next
    }
    {
      name=tolower($0);sub(/\r$/,"",name)
      if(name in pending)exit (FILENAME==ARGV[2]?4:3)
      if(FILENAME==ARGV[3]){if(FNR+n>5000)exit 5;print}
    }
    END{for(i=1;i<=n;i++)print add[i]}
  ' - "$other" "$work/old" > "$work/new"
  fi
  case "$?" in
    0) :;;2) RESULT=invalid;return;;3) RESULT=duplicate;return;;
    4) RESULT=conflict;return;;5) RESULT=large;return;;*) RESULT=write;return;;
  esac
  [ -s "$work/new" ] && [ "$(wc -c < "$work/new")" -le 1048576 ] || { RESULT=large;return; }
  commit
}
editlist() {
  case "$OP" in add|del) file=$INCLUDE;other=$EXCLUDE;; *) file=$EXCLUDE;other=$INCLUDE;; esac
  # The event argument is base64url. Require canonical round trip.
  encoded=$(printf '%s' "$ARG" | tr '_-' '/+')
  case $((${#encoded}%4)) in 2) encoded="$encoded==";; 3) encoded="$encoded=";; 1) RESULT=invalid;return;; esac
  host=$(printf '%s' "$encoded" | openssl base64 -d -A 2>/dev/null)
  [ "$(printf '%s' "$host" | openssl base64 -A)" = "$encoded" ] &&
  printf '%s\n' "$host" | awk -F. '{sub(/^\^/,"");if(NF<2 || length>253 || /[^a-z0-9.-]/)exit 1;for(i=1;i<=NF;i++) if($i=="" || length($i)>63 || $i~/^-|-$/)exit 1} END{if(NR!=1)exit 1}' || { RESULT=invalid;return; }
  case "$OP" in
    add|omit)
      [ -r "$file" ] && [ -f "$other" ] && [ ! -L "$other" ] && [ -r "$other" ] || { RESULT=readonly;return; }
      if contains_host "$other"; then RESULT=conflict;return; fi
      if contains_host "$file"; then RESULT=duplicate;return; fi
      [ "$(awk 'END{print NR}' "$file" 2>/dev/null)" -lt 5000 ] || { RESULT=large;return; };;
  esac
  prepare "$file" || return
  awk -v h="$host" -v op="$OP" '{
    line=$0; sub(/\r$/,"",line)
    if(tolower(line)==h){found=1;if(op=="del"||op=="undo")next}
    print
  } END{if(op=="add"||op=="omit"){if(!found)print h}else if(!found)exit 1}' "$work/old" > "$work/new" || { RESULT=changed;return; }
  if [ "$MANAGED:$was:$MODE:$OP" = 1:yes:list:del ] &&
     ! has_ips && ! grep -Eq '^\^?[A-Za-z0-9.-]+$' "$work/new"; then RESULT=lastdomain;return;fi
  commit
}
setgame() {
  dest=h
  decode_batch || return
  [ "${#hosts}" -le 381 ] && [ "$(printf '%s' "$hosts" | wc -l)" -eq 1 ] || { RESULT=invalid;return; }
  prepare "$GAME" || return
  current=$(awk -f "$PRIVATE/game.awk" "$work/old") || { RESULT=invalid;return; }
  [ "$(printf '%s\n' "$hosts" | sed -n 1p)" = "$current" ] || { RESULT=changed;return; }
  printf '%s\n' "$hosts" | sed -n 2p | awk -f "$PRIVATE/game.awk" > "$work/new" || { RESULT=invalid;return; }
  [ -s "$work/new" ] || { RESULT=write;return; }
  [ "$(cat "$work/new")" != "$current" ] || return 0
  commit
}
dispatch() {
  [ "$ENGINE" != missing ] || { RESULT=missing;return; }
  was=no; running && was=yes
  if [ "$MANAGED" = 1 ]; then
    case "$OP" in
      start|restart)
        if [ "$MODE" = list ] && ! has_domains && ! has_ips;then RESULT=empty;return;fi;;
      mode)
        if [ "$was" = yes ] && [ "$ARG" = list ] && ! has_domains && ! has_ips;then RESULT=empty;return;fi;;
    esac
  fi
  case "$OP" in
    start|restart|stop)
      service "$OP" || RESULT=service;;
    mode) setmode;;
    game) setgame;;
    strategy) setstrategy;;
    include|exclude|ipinclude|ipexclude) add_many;;
    remove) remove_many;;
    geoapply) geo_commit;;
    longdel)
      geo_paths && decode_batch || return
      if [ "$dest" = i ];then OP=del;else OP=undo;fi
      ARG=$encoded
      editlist;;
    add|omit|del|undo) editlist;;
    *) RESULT=invalid;;
  esac
}

work=
cleanup() {
  rm -f "$RUN/geo.request"
  if [ -n "$work" ]; then rm -f "$work/new" "$work/old"; rmdir "$work" 2>/dev/null; fi
  rmdir "$RUN/lock" 2>/dev/null
}
lock() {
  mkdir -p "$RUN" || exit 1
  retries=0
  until mkdir "$RUN/lock" 2>/dev/null;do
    [ "$retries" -lt 6 ] || exit 1
    retries=$((retries+1))
    sleep 1
  done
  trap cleanup EXIT
  trap 'exit 1' HUP INT TERM
}
handle() {
  token=$1
  case "$token" in *[!A-Za-z0-9_-]*|'') exit 1;; esac
  [ "${#token}" -le 94 ] || exit 1
  ID=$(printf '%s' "$token" | cut -c1-8)
  printf '%s\n' "$ID" | grep -Eq '^[0-9a-f]{8}$' || exit 1
  ARG=$(printf '%s' "$token" | cut -c10-)
  case "$(printf '%s' "$token" | cut -c9)" in
    q) OP=read;; s) OP=start;; t) OP=stop;; r) OP=restart;; m) OP=mode;; p) OP=strategy;;
    a) OP=add;; d) OP=del;; b) OP=omit;; e) OP=undo;;
    g) OP=geopreview;; u) OP=geoapply;; l) OP=longdel;; k) OP=remove;; v) OP=xraysets;;
    j) OP=ipinclude;; y) OP=ipexclude;; h) OP=game;;
    c) OP=chunk;; i) OP=include;; x) OP=exclude;; *) exit 1;;
  esac
  [ -d "$DATA" ] || exit 1
  lock
  if [ "$OP" = chunk ] || [ "$OP" = geopreview ] || [ "$OP" = xraysets ];then
    case "$OP" in chunk) receive_part;; geopreview) geo_preview;; esac
    {
      printf '{"id":"%s","result":"%s"' "$ID" "$RESULT"
      if [ "$OP" = xraysets ];then
        printf ',"sets":['
        xray_sets | sort -u | awk '{printf "%s\"%s\"",sep,$0;sep=","}'
        printf ']'
      fi
      if [ "$OP" = geopreview ] && [ "$RESULT" = ok ];then
        printf ',"job":"%s","duplicates":%d,"conflicts":%d,"skip":%d,"names":[' "$job" "$duplicates" "$conflicts" "$skipped"
        domains "$RUN/geo.add"
        printf ']'
      fi
      printf '}\n'
    } > "$DATA/upload.new" && chmod 644 "$DATA/upload.new" && mv -f "$DATA/upload.new" "$DATA/upload.json"
    return
  fi
  detect
  if [ "$OP" != read ]; then
    [ "$(cut -d ' ' -f1 "$RUN/last" 2>/dev/null)" != "$ID" ] || exit 0
    dispatch
    printf '%s %s\n' "$ID" "$RESULT" > "$RUN/last"
    printf '%s %s %s\n' "$(date +%s)" "$OP" "$RESULT" >> "$RUN/history"
    tail -n 40 "$RUN/history" > "$RUN/short" && mv "$RUN/short" "$RUN/history"
  fi
  publish
}
menu() {
  [ -f "$CACHE" ] || cp "$TREE" "$CACHE" || return 1
  entry=
  if [ "$1" = add ]; then
    entry="{url: \"$am_webui_page\", tabName: \"Zapret 1\"}, // zapretui-tab"
  fi
  # Insert at the end of the native VPN tab array, alongside X-RAY if installed.
  awk -v line="$entry" '
    /\/\/ zapretui-tab[[:space:]]*$/ {next}
    /index[[:space:]]*:/ {vpn=($0~/index[[:space:]]*:[[:space:]]*"menu_VPN"/)}
    vpn && /url[[:space:]]*:[[:space:]]*"NULL"/ && /__INHERIT__/ && line!="" && !done {print line;done=1}
    {print}
    END{if(line!=""&&!done)exit 1}
  ' "$CACHE" > "$RUN/menu" || return 1
  # The cache can already be bind mounted by other addons. Preserve that inode.
  cat "$RUN/menu" > "$CACHE" || return 1
  if ! grep -Fq ' '"$TREE"' ' /proc/mounts; then mount -o bind "$CACHE" "$TREE" || return 1;fi
}
mount_ui() {
  [ -r /usr/sbin/helper.sh ] || fail 'Merlin helper.sh missing'
  set +u
  . /usr/sbin/helper.sh
  am_get_webui_page "$APP/index.asp"
  case "$am_webui_page" in user[1-9].asp|user1[0-9].asp|user20.asp) :;; *) fail 'No free Merlin web page slot';; esac
  pagefile=$WEB/$am_webui_page
  [ ! -L "$WEB/${am_webui_page%.asp}.title" ] || fail 'Unexpected page title symlink'
  if [ -e "$pagefile" ] || [ -L "$pagefile" ]; then
    [ "$(readlink "$pagefile")" = "$APP/index.asp" ] || fail 'Merlin page already belongs to another add-on'
  fi
  [ ! -L "$DATA" ] || fail 'Unexpected state symlink'
  mkdir -p "$DATA" && chmod 755 "$DATA" || fail 'Cannot create state directory'
  [ -L "$pagefile" ] || ln -s "$APP/index.asp" "$pagefile" || fail 'Cannot mount page'
  printf 'Zapret 1\n' > "$WEB/${am_webui_page%.asp}.title" || { unpage;fail 'Cannot create page title'; }
  menu add || { unpage;fail 'VPN tab array or menu bind unavailable'; }
  ID=initial
  detect
  publish || { menu remove;unpage;fail 'Cannot write status'; }
  say "ZapretUI mounted on /$am_webui_page"
}
unpage() {
  for pagefile in "$WEB"/user*.asp; do
    [ "$(readlink "$pagefile")" = "$APP/index.asp" ] || continue
    rm -f "$pagefile" "${pagefile%.asp}.title"
  done
  rm -f "$DATA/state.json" "$DATA/state.new" "$DATA/upload.json" "$DATA/upload.new" "$RUN/upload"
  rm -f "$RUN/geo.receipt" "$RUN/geo.add" "$RUN/geo.stats"
  rmdir "$DATA" 2>/dev/null || :
}
hook() {
  hookfile=$SCRIPTS/$1
  [ ! -L "$hookfile" ] || return 1
  [ -s "$hookfile" ] || printf '#!/bin/sh\n' > "$hookfile" || return 1
  chmod +x "$hookfile" || return 1
  grep -Fqx "$2 # zapretui-hook" "$hookfile" && return 0
  # Insert before any early exit in an existing script.
  sed -i "1a\\
$2 # zapretui-hook" "$hookfile" && grep -Fqx "$2 # zapretui-hook" "$hookfile"
}
unhook() {
  for script in services-start service-event-end; do
    if [ -f "$SCRIPTS/$script" ] && [ ! -L "$SCRIPTS/$script" ]; then sed -i '/# zapretui-hook$/d' "$SCRIPTS/$script";fi
  done
}
case "${1:-}" in
  event)
    shift
    event="$*"
    case "$event" in
      'restart zui'*) handle "${event#restart zui}";;
      restart_zui*) handle "${event#restart_zui}";;
      'restart httpd'|'start httpd'|restart_httpd|start_httpd) sleep 3;lock;mount_ui;;
    esac;;
  mount) lock;mount_ui;;
  resources) detect;echo 'Resource snapshot in KiB (RSS for processes)';resources;echo;;
  install)
    nvram get rc_support | grep -qw am_addons || fail 'Merlin add-ons not supported'
    [ "$(nvram get jffs2_scripts)" = 1 ] || fail 'Enable JFFS custom scripts in Administration > System'
    [ -x "$APP/zapretui.sh" ] && [ -f "$APP/index.asp" ] || fail 'Install the complete package first'
    lock
    [ ! -L "$SCRIPTS/services-start" ] && [ ! -L "$SCRIPTS/service-event-end" ] || fail 'Linked Merlin hooks require manual registration'
    mount_ui
    hook services-start "$APP/zapretui.sh mount &" &&
    hook service-event-end 'case "$*" in "restart zui"*|restart_zui*|"restart httpd"|"start httpd"|restart_httpd|start_httpd) /jffs/addons/zapretui/zapretui.sh event "$@" & ;; esac' ||
      { unhook;menu remove;unpage;fail 'Cannot register hooks'; };;
  uninstall)
    lock;detect
    if [ "$MANAGED" = 1 ] && running; then service stop || fail 'Stop the managed engine before uninstalling';fi
    unhook;menu remove;unpage
    say 'Unregistered. Engine and add-on source files retained.';;
  check)
    detect
    printf 'Engine %s\nMode %s\n' "$ENGINE" "$MODE"
    for tool in openssl awk sed mkdir;do type "$tool" >/dev/null 2>&1 || say "Missing tool: $tool";done
    [ -r /proc/net/netfilter/nfnetlink_queue ] || say 'NFQUEUE counters unavailable'
    [ "$ENGINE" != missing ];;
  *) fail 'Use check, resources, install, mount or uninstall';;
esac


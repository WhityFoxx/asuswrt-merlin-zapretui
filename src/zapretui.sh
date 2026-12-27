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
INIT=/opt/etc/init.d/S51nfqws2
CONF=/opt/etc/nfqws2/nfqws2.conf
INCLUDE=/opt/etc/nfqws2/lists/user.list
EXCLUDE=/opt/etc/nfqws2/lists/exclude.list
RUN=/tmp/zapretui
PRIVATE=/opt/share/zapretui
PIDFILE=/opt/var/run/nfqws2.pid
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
  if [ -f "$PRIVATE/nfqws2.conf" ] && [ -x "$PRIVATE/launcher.sh" ];then
    MANAGED=1
    INIT=$PRIVATE/launcher.sh
    CONF=$PRIVATE/nfqws2.conf
    INCLUDE=$PRIVATE/lists/user.list
    EXCLUDE=$PRIVATE/lists/exclude.list
    PIDFILE=$RUN/managed.pid
  fi
  if [ "$ENGINE" != classic ] && [ -f "$CONF" ] && [ -x "$INIT" ]; then
    ENGINE=zapret2
    case "$(setting NFQWS_EXTRA_ARGS)" in
      '$MODE_LIST') MODE=list;; '$MODE_ALL') MODE=all;; '$MODE_AUTO') MODE=auto;;
    esac
    if [ "$MANAGED" = 1 ] && [ "$MODE" != custom ] &&
       grep -Fqx '# ZapretUI Flowseal v1' "$PRIVATE/service.sh" 2>/dev/null &&
       grep -Fqx 'NFQWS_ARGS_CUSTOM=""' "$CONF" &&
       grep -Fqx 'NFQWS_ARGS_UDP=""' "$CONF" &&
       grep -Fqx 'NFQWS_ARGS_IPSET=""' "$CONF";then FLOW=1;fi
    num=$(setting NFQUEUE_NUM)
    case "$num" in ''|*[!0-9]*) :;; *) QUEUE=$num;; esac
  elif [ -f /opt/zapret/config ] && [ -x /opt/zapret/init.d/sysv/zapret ]; then
    ENGINE=classic
    INIT=/opt/zapret/init.d/sysv/zapret
    CONF=/opt/zapret/config
    INCLUDE=/opt/zapret/ipset/zapret-hosts-user.txt
    EXCLUDE=/opt/zapret/ipset/zapret-hosts-user-exclude.txt
    QUEUE=200
    num=$(setting QNUM)
    case "$num" in ''|*[!0-9]*) :;; *) QUEUE=$num;; esac
    case "$(setting MODE_FILTER)" in
      hostlist) MODE=list;; autohostlist) MODE=auto;; none) MODE=all;;
    esac
  fi
}
running() {
  PID=
  if [ "$ENGINE" = zapret2 ]; then
    read -r PID 2>/dev/null < "$PIDFILE" || :
    case "$PID" in ''|*[!0-9]*) PID=;; *)
      bin=/opt/usr/bin/nfqws2
      [ "$MANAGED" != 1 ] || bin=$PRIVATE/nfqws2
      [ "$(tr '\0' '\n' 2>/dev/null < "/proc/$PID/cmdline" | head -n 1)" = "$bin" ] || PID=;;
    esac
  elif [ "$ENGINE" = classic ]; then
    PID=$(pidof nfqws 2>/dev/null | awk '{print $1}')
  fi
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
  awk 'NR>5000 {exit} {sub(/\r$/,"")} /^[A-Za-z0-9.-]+$/ && length<=253 {
    printf "%s\"%s\"",sep,tolower($0);sep=","
  }' "$1"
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
  case "$ENGINE" in
    zapret2) tcp=$(setting TCP_PORTS | clean); udp=$(setting UDP_PORTS | clean); wan=$(setting ISP_INTERFACE | clean);;
    classic) tcp=$(setting NFQWS_PORTS_TCP | clean); udp=$(setting NFQWS_PORTS_UDP | clean);;
  esac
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
    printf '"resources":';resources;printf ','
    printf '"include":['; domains "$INCLUDE"; printf '],"exclude":['; domains "$EXCLUDE"
    printf '],"history":['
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
  if [ "$was" = yes ] && ! service restart; then
    if mv -f "$target.zui-backup" "$target" && service restart; then RESULT=rollback
    else RESULT=recovery; fi
  fi
}
setmode() {
  [ "$MODE" != custom ] || { RESULT=custom; return; }
  case "$ARG" in list|auto|all) :;; *) RESULT=invalid;return;; esac
  [ "$MODE" != "$ARG" ] || return 0
  if [ "$ENGINE" = zapret2 ]; then
    key=NFQWS_EXTRA_ARGS
    case "$ARG" in
      list) val='"$MODE_LIST"';; auto) val='"$MODE_AUTO"';; all) val='"$MODE_ALL"';;
    esac
    grep -q "^MODE_$(printf '%s' "$ARG" | tr a-z A-Z)=" "$CONF" || { RESULT=custom; return; }
  else
    key=MODE_FILTER
    case "$ARG" in list) val=hostlist;; auto) val=autohostlist;; all) val=none;; esac
  fi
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
  printf '%s\n' "$ARG" | grep -Eq '^[ix][0-9a-f]{8}[0-9]{4}[A-Za-z0-9_-]{1,72}$' || { RESULT=invalid;return; }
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
add_many() {
  case "$OP" in
    include) dest=i; file=$INCLUDE;other=$EXCLUDE;;
    exclude) dest=x; file=$EXCLUDE;other=$INCLUDE;;
  esac
  printf '%s\n' "$ARG" | grep -Eq '^[0-9a-f]{8}[0-9]{5}$' || { RESULT=invalid;return; }
  job=$dest$(printf '%s' "$ARG" | cut -c1-8)
  size=$(printf '%s' "$ARG" | cut -c9-)
  raw=$(cat "$RUN/upload" 2>/dev/null) || { RESULT=changed;return; }
  case "$raw" in "$job"*) :;; *) RESULT=changed;return;;esac
  rm -f "$RUN/upload" || { RESULT=write;return; }
  encoded=$(printf '%s' "${raw#"$job"}" | tr '_-' '/+')
  [ "$(printf '%05d' "${#encoded}")" = "$size" ] || { RESULT=changed;return; }
  case $((${#encoded}%4)) in 2) encoded="$encoded==";;3) encoded="$encoded=";;1) RESULT=invalid;return;;esac
  hosts=$(printf '%s' "$encoded" | openssl base64 -d -A 2>/dev/null) || { RESULT=invalid;return; }
  [ -n "$hosts" ] && [ "$(printf '%s' "$hosts" | openssl base64 -A)" = "$encoded" ] || { RESULT=invalid;return; }
  [ -f "$other" ] && [ ! -L "$other" ] && [ -r "$other" ] || { RESULT=readonly;return; }
  prepare "$file" || return
  # Validate the entire batch again against both live files before swapping.
  printf '%s\n' "$hosts" | awk -F. '
    FILENAME=="-" {
      if(FNR>256)exit 5
      if(NF<2 || length>63 || /[^a-z0-9.-]/)exit 2
      for(i=1;i<=NF;i++)if($i=="" || $i~/^-|-$/)exit 2
      if($0 in pending)exit 3
      pending[$0]=1; add[++n]=$0; next
    }
    {
      name=tolower($0);sub(/\r$/,"",name)
      if(name in pending)exit (FILENAME==ARGV[2]?4:3)
      if(FILENAME==ARGV[3]){if(FNR+n>5000)exit 5;print}
    }
    END{for(i=1;i<=n;i++)print add[i]}
  ' - "$other" "$work/old" > "$work/new"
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
  printf '%s\n' "$host" | awk -F. 'NF<2 || length>63 || /[^a-z0-9.-]/ {exit 1} {for(i=1;i<=NF;i++) if($i=="" || $i~/^-|-$/)exit 1} END{if(NR!=1)exit 1}' || { RESULT=invalid;return; }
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
     ! grep -Eq '^[A-Za-z0-9.-]+$' "$work/new"; then RESULT=lastdomain;return;fi
  commit
}
dispatch() {
  [ "$ENGINE" != missing ] || { RESULT=missing;return; }
  was=no; running && was=yes
  if [ "$MANAGED" = 1 ]; then
    case "$OP" in
      start|restart)
        if [ "$MODE" = list ] && ! grep -Eq '^[A-Za-z0-9.-]+$' "$INCLUDE";then RESULT=empty;return;fi;;
      mode)
        if [ "$was" = yes ] && [ "$ARG" = list ] && ! grep -Eq '^[A-Za-z0-9.-]+$' "$INCLUDE";then RESULT=empty;return;fi;;
    esac
  fi
  case "$OP" in
    start|restart|stop)
      if [ "$ENGINE" = classic ] && [ "$OP" != stop ] && [ "$(setting NFQWS_ENABLE)" != 1 ]; then RESULT=disabled;return;fi
      service "$OP" || RESULT=service;;
    mode) setmode;;
    strategy) setstrategy;;
    include|exclude) add_many;;
    add|omit|del|undo) editlist;;
    *) RESULT=invalid;;
  esac
}

work=
cleanup() {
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
    c) OP=chunk;; i) OP=include;; x) OP=exclude;; *) exit 1;;
  esac
  [ -d "$DATA" ] || exit 1
  lock
  if [ "$OP" = chunk ];then
    receive_part
    printf '{"id":"%s","result":"%s"}\n' "$ID" "$RESULT" > "$DATA/upload.new" &&
      chmod 644 "$DATA/upload.new" && mv -f "$DATA/upload.new" "$DATA/upload.json"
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
    entry="{url: \"$am_webui_page\", tabName: \"Zapret\"}, // zapretui-tab"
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
  printf 'Zapret\n' > "$WEB/${am_webui_page%.asp}.title" || { unpage;fail 'Cannot create page title'; }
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


#!/bin/sh
# Private engine. No service is enabled at install time.
export PATH=/opt/sbin:/opt/bin:/opt/usr/sbin:/opt/usr/bin:/usr/sbin:/usr/bin:/sbin:/bin
D=/opt/share/zapretui
R=/tmp/zapretui
umask 077
mkdir -p "$R" || exit 1
ZUI_WAIT=
if iptables -w -t mangle -L POSTROUTING -n >/dev/null 2>&1;then ZUI_WAIT=-w;fi
export ZUI_WAIT
active() {
  case "$1" in ''|*[!0-9]*|0) return 1;;esac
  [ "$(tr '\0' '\n' 2>/dev/null < "/proc/$1/cmdline" | head -n 1)" = "$D/nfqws2" ]
}
stop_managed() {
  old=$(cat "$R/managed.pid" 2>/dev/null)
  "$D/service.sh" stop || return 1
  for attempt in 1 2 3 4 5; do
    active "$old" || return 0
    sleep 1
  done
  if active "$old";then
    echo 'Original process has not exited. Check service status.'
    [ -e "$R/managed.pid" ] || printf '%s\n' "$old" > "$R/managed.pid"
    return 1
  fi
}
case "$1" in
  start|restart)
    if grep -Fqx 'NFQWS_EXTRA_ARGS="$MODE_LIST"' "$D/nfqws2.conf" &&
       ! grep -Eq '^[A-Za-z0-9.-]+$' "$D/lists/user.list"; then
      echo 'Add an included domain first.';exit 1
    fi
    if ! iptables $ZUI_WAIT -t mangle -L POSTROUTING -n >/dev/null 2>&1; then
      echo 'No compatible iptables mangle support.';exit 1
    fi
    queue=$(awk -F= '/^NFQUEUE_NUM=/{gsub(/"/,"",$2);print $2}' "$D/nfqws2.conf")
    case "$queue" in ''|*[!0-9]*) echo 'Invalid queue number.';exit 1;;esac
    if [ "$1" = restart ] && active "$(cat "$R/managed.pid" 2>/dev/null)";then
      stop_managed || exit 1
    fi
    if [ -f /proc/net/netfilter/nfnetlink_queue ] &&
       awk -v q="$queue" '$1==q{found=1} END{exit !found}' /proc/net/netfilter/nfnetlink_queue; then
      echo "NFQUEUE $queue is already in use.";exit 1
    fi
    set -- start
    ;;
  stop) stop_managed;exit $?;;
  status|firewall_iptables) ;;
  *) exit 1;;
esac
exec "$D/service.sh" "$@"

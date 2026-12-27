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
case "$1" in
  start|restart)
    if grep -Fqx 'NFQWS_EXTRA_ARGS="$MODE_LIST"' "$D/nfqws2.conf" &&
       ! grep -Eq '^[A-Za-z0-9.-]+$' "$D/lists/user.list"; then
      echo 'Add an included domain first.';exit 1
    fi
    if [ "$1" = start ] && [ -f /proc/net/netfilter/nfnetlink_queue ] &&
       awk '$1==300{found=1} END{exit !found}' /proc/net/netfilter/nfnetlink_queue; then
      echo 'NFQUEUE 300 is already in use.';exit 1
    fi
    if ! iptables $ZUI_WAIT -t mangle -L POSTROUTING -n >/dev/null 2>&1; then
      echo 'No compatible iptables mangle support.';exit 1
    fi
    ;;
  stop|status|firewall_iptables) ;;
  *) exit 1;;
esac
exec "$D/service.sh" "$@"

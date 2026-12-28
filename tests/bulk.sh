# In the disposable BusyBox namespace after geosite.sh.
[ "$g" = /jffs/addons/zapretui ] && [ -f /expected-classic ] || exit 1
set -eu
cat >"$d/launcher.sh" <<'STUB'
#!/bin/sh
echo "$1" >>/actions
if [ -f /fail-once ];then rm /fail-once;exit 1;fi
case "$1" in
  stop) rm -f /tmp/zapretui/classic.pid;;
  restart) echo 333 >/tmp/zapretui/classic.pid;;
  *) exit 1;;
esac
STUB
sed -i 's/^MODE_FILTER=.*/MODE_FILTER=hostlist/' "$d/nfqws.conf"
seq=0
snapshot(){
  event 321a0000q
  iv=$(sed -n 's/.*"includeRevision":"\([0-9a-f]*\)".*/\1/p' "$state")
  xv=$(sed -n 's/.*"excludeRevision":"\([0-9a-f]*\)".*/\1/p' "$state")
  [ "${#iv}" = 64 ] && [ "${#xv}" = 64 ]
}
bulk(){
  seq=$((seq+1))
  data=$(printf '%s' "$2" | base64 -w 0 | tr '/+' '_-' | tr -d '=')
  length=${#data}
  j=0
  while [ -n "$data" ]; do
    event "bb123456c$1""81000000$(printf %04d "$j")$(printf %s "$data" | cut -c1-72)"
    data=$(printf %s "$data" | cut -c73-)
    j=$((j+1))
  done
  event "$(printf 'cc%06d' "$seq")k$1""81000000$(printf %05d "$length")"
  grep -Fq "\"result\":\"$3\"" "$state" || { echo "unexpected bulk result $seq";head -c 190 "$state";exit 1; }
}
printf '# keep\r\nONE.Test\r\n^two.test\n\nthree.test\ntwo.test\none.test\n# last' >"$user"
printf 'exclude.test\n^strict.test\n' >"$exclude"
cp "$exclude" /exclude-control
cp "$d/lists/auto.list" /auto-control
snapshot
echo 'changed.test' | cat - "$user" >/changed
cp /changed "$user"
bulk i "$iv:5:s:all" changed
cmp "$user" /changed
snapshot
bulk i "$iv:4:n:x05" invalid
bulk i "$iv:2:s:x50" invalid
bulk i "$iv:6:n:all" lastdomain
bulk i "$iv:6:n:xf3" lastdomain
bulk x "$xv:2:s:all" changed
test ! -f /actions
cmp "$user" /changed
touch /fail-once
bulk i "$iv:2:n:x50" rollback
cmp "$user" /changed
bulk i "$iv:2:n:x50" ok
printf '# keep\r\nONE.Test\r\n\nthree.test\ntwo.test\none.test\n# last' >/expected-remaining
cmp "$user" /expected-remaining
cmp "$user.zui-backup" /changed
cmp "$exclude" /exclude-control
snapshot
bulk x "$xv:2:n:all" ok
test ! -s "$exclude"
cmp "$exclude.zui-backup" /exclude-control
test -s "$r/classic.pid"
bulk i "$iv:4:s:all" ok
printf '# keep\r\n\n# last' >/expected-comments
cmp "$user" /expected-comments
test ! -s "$r/classic.pid"
printf 'restart\nrestart\nrestart\nrestart\nstop\n' >/expected-actions
cmp /actions /expected-actions
awk 'BEGIN{for(i=1;i<=5000;i++)print i ".test"}' >"$user"
snapshot
mask=$(awk 'BEGIN{printf "x";for(i=1;i<=1250;i++)printf "a"}')
bulk i "$iv:2500:n:$mask" ok
awk 'BEGIN{for(i=1;i<=5000;i+=2)print i ".test"}' >/expected-odd
cmp "$user" /expected-odd
snapshot
bulk i "$iv:2500:n:all" ok
test ! -s "$user"
cmp /actions /expected-actions
cmp "$d/lists/auto.list" /auto-control
echo 'Bulk removal, stale list, rollback, scoped clear, stop consent and 5000 entries passed'

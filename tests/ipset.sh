# Inside the disposable BusyBox namespace, after bulk.sh.
[ "$g" = /jffs/addons/zapretui ] && [ -f /expected-classic ] || exit 1
set -eu
ipadd(){
  seq=$((seq+1))
  data=$(printf '%s' "$2" | base64 -w 0 | tr '/+' '_-' | tr -d '=')
  length=${#data}
  j=0
  while [ -n "$data" ]; do
    event "bb123456c$1""81000000$(printf %04d "$j")$(printf %s "$data" | cut -c1-72)"
    data=$(printf %s "$data" | cut -c73-)
    j=$((j+1))
  done
  event "$(printf 'dd%06d' "$seq")$1""81000000$(printf %05d "$length")"
  grep -Fq "\"result\":\"$3\"" "$state" || { echo "unexpected IP result $seq";head -c 190 "$state";exit 1; }
}
ipin=$d/lists/ipinclude.list
ipout=$d/lists/ipexclude.list
for bad in 0.0.0.0/0 1.2.3.4/33 1.2.3.4/24 1.2.3.4/ 1.2.3.256 1.02.3.4 ::1 example.com '#comment' '1.2.3.4;echo'; do
  ipadd j "192.0.2.1
$bad" invalid
  test ! -s "$ipin"
done
ipadd j '192.0.2.1/32
192.0.2.1' duplicate
ipadd j '192.0.2.1/32
203.0.113.0/24
198.51.100.128/25
255.255.255.254/31' ok
grep -Fq '"ipinclude":["192.0.2.1","203.0.113.0/24","198.51.100.128/25","255.255.255.254/31"]' "$state"
ipadd y '192.0.2.1' conflict
ipadd y '203.0.113.9' ok
test ! -s "$user"
echo 333 >"$r/classic.pid"
echo test.org >"$user"
snapshot
bulk i "$iv:1:n:all" ok
test -s "$r/classic.pid"
rev=$(sed -n 's/.*"ipincludeRevision":"\([0-9a-f]*\)".*/\1/p' "$state")
bulk j "$rev:2:n:x5" ok
printf '203.0.113.0/24\n255.255.255.254/31\n' >/expected-ip
cmp "$ipin" /expected-ip
bulk j "$rev:4:n:all" changed
rev=$(sed -n 's/.*"ipincludeRevision":"\([0-9a-f]*\)".*/\1/p' "$state")
bulk j "$rev:2:n:all" lastdomain
touch /fail-once
bulk j "$rev:2:s:all" rollback
cmp "$ipin" /expected-ip
bulk j "$rev:2:s:all" ok
test ! -s "$r/classic.pid"
test ! -s "$ipin"
grep -Fxq '203.0.113.9' "$ipout"
echo 'IPv4 validation, IPSet isolation, IP-only mode, clear and rollback passed'

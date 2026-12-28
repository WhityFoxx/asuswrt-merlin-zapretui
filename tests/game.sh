# Inside the disposable BusyBox namespace, after xrayip.sh.
[ "$g" = /jffs/addons/zapretui ] && [ -f /expected-classic ] || exit 1
set -eu
off=off:ipset:1024-65535:1024-65535
both=both:ipset:1024-65535:1024-65535
udp=udp:all:27015:30000-30005,31000
: >"$ipin"
: >/actions
cp "$d/nfqws.conf" /before-games
for bad in tcp:all:1023:1024 tcp:all:1024:65536 tcp:all:1025-1024:1024 udp:all:1234:2345,2345 tcp:none:1024:1024 other:ipset:1024:1024 'tcp:all:2000:3000;id' 'udp:ipset:1024:1025
tcp:all:1024:1024';do
  ipadd h "$off
$bad" invalid
done
ipadd h "$off
$both" ok
grep -Fq '"gameEffective":"ipset - -"' "$state"
ipadd h "$off
$udp" changed
test ! -s /actions
echo 333 >"$r/classic.pid"
echo 192.0.2.1 >"$ipin"
snapshot
grep -Fq '"gameEffective":"ipset 1024-2052,' "$state"
check_rules(){
  (
    sed '/^mkdir -p "\$R"/,$d' /zapretui/runtime/launcher.sh >/gamefunc
    . /gamefunc
    nvram(){ case "$2" in lan_ipaddr)echo 192.168.50.1;;lan_netmask)echo 255.255.255.0;;esac; }
    ipt(){ echo "$*" >> /gametables; }
    : >/gametables
    options
    game_attach
  )
}
check_rules
grep -Fq -- '-s 192.168.50.1/255.255.255.0 -o eth4 -p tcp --dport 1024:2052 ' /gametables
grep -Fq -- '-p udp --sport 50101:65535 ' /gametables
test "$(grep -c NFQUEUE /gametables)" = 18
touch /fail-once
ipadd h "$both
$udp" rollback
grep -Fxq "$both" "$d/game.conf"
ipadd h "$both
$udp" ok
check_rules
grep -Fq -- '-p udp --dport 30000:30005 ' /gametables
grep -Fq -- '-p udp --sport 31000 ' /gametables
test "$(grep -c NFQUEUE /gametables)" = 4
ipadd h "$udp
$off" ok
check_rules
test ! -s /gametables
test "$(grep -c '^restart$' /actions)" = 4
ipadd h "$off
tcp:all:27015:30000" ok
check_rules
grep -Fq -- '-p tcp --dport 27015 ' /gametables
test "$(grep -c NFQUEUE /gametables)" = 2
cmp "$d/nfqws.conf" /before-games
echo 'Game Filter modes, LAN ranges, Discord priority, rollback, stale edits and disable passed'

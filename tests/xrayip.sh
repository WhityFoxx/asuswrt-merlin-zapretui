# Test only in the disposable BusyBox namespace. No router commands.
[ "$g" = /jffs/addons/zapretui ] && [ -f /expected-classic ] || exit 1
set -eu
event a8123456v
grep -Fq '"sets":[]' "$up"
preview j22000000 'ipset:private'
grep -q '"result":"xraymissing"' "$up"
mkdir -p /opt/share/xrayui /opt/sbin
cat >/sbin/ipset <<'TOOL'
#!/bin/sh
echo "$@" >> /ipset-calls
case "$*" in
 'list -n') printf 'XRAYUI_PROXY4\nXRAYUI_BYPASS4_NET\nXRAYUI_PROXY6\nOTHER\n';;
 'save XRAYUI_PROXY4') printf 'create XRAYUI_PROXY4 hash:net family inet timeout 86400\nadd XRAYUI_PROXY4 192.0.2.31 timeout 60\n';;
 'save XRAYUI_BYPASS4_NET') printf 'create XRAYUI_BYPASS4_NET hash:net family inet\nadd XRAYUI_BYPASS4_NET 203.0.113.0/24\n';;
 *) echo bad >/bad-operation;exit 1;;
esac
TOOL
chmod +x /sbin/ipset
preview j22000001 'ipset:xrayui_proxy4'
grep -Fq '"names":["192.0.2.31"]' "$up" || { cat "$up";exit 1; }
preview j22000002 'ipset:xrayui_other'
grep -q '"result":"xraymissing"' "$up"
preview j22000003 'ipset:../bad'
grep -q '"result":"invalid"' "$up"
test ! -e /bad-operation
v=/opt/share/xrayui/v2dat
db=/opt/sbin/geoip.dat
# Synthetic GeoIP protobuf with tag TEST, 192.0.2.0/24 and 2001:db8::/32.
printf '\012\046\012\004TEST\022\010\012\004\300\000\002\000\020\030\022\024\012\020\040\001\015\270\000\000\000\000\000\000\000\000\000\000\000\000\020\040' >"$db"
cp "$db" /unchanged-db
cat >"$v" <<'TOOL'
#!/bin/sh
case "$*" in
 'unpack geoip -p -t /opt/sbin/geoip.dat') echo test;;
 'unpack geoip -p -f test /opt/sbin/geoip.dat') printf '# test (2 cidr)\n192.0.2.0/24\n2001:db8::/32\n';;
 'unpack geoip -p -f partial /opt/sbin/geoip.dat') printf '# partial (2 cidr)\n192.0.2.1/32\n';;
 'unpack geoip -p -f huge /opt/sbin/geoip.dat') awk 'BEGIN{print "# huge (5001 cidr)";for(i=0;i<5001;i++)printf "10.0.%d.%d/32\n",int(i/256),i%256}';;
 *) exit 0;;
esac
TOOL
chmod +x "$v"
preview j22000004 'ipset:partial'
grep -q '"result":"xraymissing"' "$up"
preview j22000005 'ipset:huge'
grep -q '"result":"large"' "$up"
test ! -s "$ipin"
for cpu in mock arm64 armv7;do
  if [ "$cpu" != mock ];then
    test -x "/bin/v2dat-$cpu" || continue
    q=arm;[ "$cpu" != arm64 ] || q=aarch64
    printf '#!/bin/sh\nexec /bin/qemu-%s-static /bin/v2dat-%s "$@"\n' "$q" "$cpu" >"$v"
    "$v" unpack geoip -p -f test "$db"
  fi
  event a8123456v
  grep -Fq '"ipset:test"' "$up" || { cat "$up";exit 1; }
  grep -Fq '"ipset:XRAYUI_PROXY4"' "$up"
  ! grep -Eq 'PROXY6|OTHER' "$up" || exit 1
  preview j22000006 'ipset:unknown'
  grep -q '"result":"unknownsite"' "$up"
  preview j22000007 'geoip:test
ipset:xrayui_proxy4
198.51.100.2'
  grep -Fq '"skip":1' "$up" || { cat "$up";exit 1; }
  grep -Fq '"192.0.2.0/24"' "$up"
  test ! -s "$ipin"
  echo "Xray set discovery and preview passed ($cpu)"
done
echo '198.51.100.3' >"$ipin"
event ac000007uj22000007
grep -q '"result":"changed"' "$state"
preview j22000008 'ipset:test
198.51.100.3'
grep -q '"duplicates":1' "$up"
event ac000008uj22000008
grep -q '"result":"ok"' "$state"
grep -Fxq '198.51.100.3' "$ipin"
grep -Fxq '192.0.2.0/24' "$ipin"
preview j22000009 'ipset:xrayui_proxy4'
grep -Fq '"names":[]' "$up"
preview y22000010 'ipset:xrayui_bypass4_net'
event ac000010uy22000010
grep -Fxq '203.0.113.0/24' "$ipout"
grep -Fxq '203.0.113.9' "$ipout"
cmp "$db" /unchanged-db
test ! -e /bad-operation
echo 'Xray read-only imports, stale preview and coverage passed'
if [ -s /real-geoip.dat ];then
  cp /real-geoip.dat "$db"
  event a8100001v
  grep -q '"ipset:google"' "$up"
  grep -q '"ipset:telegram"' "$up"
  preview j22000011 'ipset:google
ipset:telegram'
  grep -q '"result":"ok"' "$up" || { head -c 140 "$up";exit 1; }
  echo "Real database IPv4 rows and stats: $(wc -l <"$r/geo.add") $(cat "$r/geo.stats")"
  [ "$(wc -l <"$r/geo.add")" -gt 1000 ]
  event ac000011uj22000011
  grep -q '"result":"ok"' "$state"
  awk -v op=check -f "$d/ipset.awk" "$ipin"
  preview j22000012 'ipset:google
ipset:telegram'
  grep -Fq '"names":[]' "$up"
  echo 'Real Xray GeoIP multi-tag import and repeat passed'
fi

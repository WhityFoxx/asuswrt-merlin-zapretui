#!/bin/bash
# Linux, as ordinary user, static BusyBox path and v0.3.4 archive as arguments.
set -eu
[ "$(id -u)" != 0 ] || exit 1
stage=$(mktemp -d /tmp/zui-migration.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
mkdir "$stage"/{bin,sbin,dev,etc}
cp "$1" "$stage/bin/busybox"
chmod +x "$stage/bin/busybox"
cp tests/geosite.sh "$stage/geosite.sh"
cp tests/bulk.sh "$stage/bulk.sh"
cp tests/ipset.sh "$stage/ipset.sh"
cp tests/xrayip.sh "$stage/xrayip.sh"
cp tests/game.sh "$stage/game.sh"
if [ -n "${5:-}" ];then cp "$5" "$stage/real-geoip.dat";fi
if [ -n "${4:-}" ];then
  cp "$4/v2dat-arm64" "$4/v2dat-armv7" "$4/qemu-arm-static" "$4/qemu-aarch64-static" "$stage/bin/"
  chmod 755 "$stage/bin/"*
fi
cp "$2" "$stage/old.tgz"
cp "$3" "$stage/classic.tgz"
cp dist/zapretui-1.5.0.tar.gz "$stage/package.tgz"
cd "$stage"
: > dev/null
cat > check.sh <<'TEST'
set -eu
export PATH=/sbin:/bin
/bin/busybox --install -s /bin
rm -f /bin/mktemp
mkdir -p /tmp/zapretui /usr/sbin /jffs/addons /jffs/scripts /opt/bin /opt/share /www/user /www/require/modules /proc/net/netfilter /sys/class/net/eth4
touch /proc/mounts /proc/net/netfilter/nfnetlink_queue /proc/meminfo /opt/bin/opkg
chmod +x /opt/bin/opkg
echo 'am_get_webui_page(){ am_webui_page=user7.asp; }' >/usr/sbin/helper.sh
printf 'index: "menu_VPN"\n{url: "user1.asp", tabName: "Xray"},\n{url: "NULL",tabName: "__INHERIT__"}\n' >/www/require/modules/menuTree.js
printf '#!/bin/sh\necho xray\n' >/jffs/scripts/services-start
printf '#!/bin/sh\ncase "$2" in rc_support) echo am_addons;; jffs2_scripts) echo 1;; productid) echo RT-AX58U;;esac\n' > /sbin/nvram
printf '#!/bin/sh\necho aarch64\n' > /sbin/uname
printf '#!/bin/sh\necho fake 999999 0 999999 0%% /opt\n' >/sbin/df
printf '#!/bin/sh\necho default via 1.2.3.4 dev eth4\n' >/sbin/ip
printf '#!/bin/sh\necho "$*" >>/ipt-calls\ncase "$*" in *"-nL zuc_"*)exit 1;; *"-C "*)test -e /tmp/zapretui/classic.rules;exit $?;;esac\nexit 0\n' >/sbin/iptables
printf '#!/bin/sh\n[ "$1" = nfqws2 ] && [ -f /old-up ] && echo 200\n' >/sbin/pidof
for c in chown mount sleep;do printf '#!/bin/sh\nexit 0\n' > /sbin/$c;done
chmod +x /sbin/*
mkdir /old
tar -xzf old.tgz -C /old
tar -xzf package.tgz
d=/opt/share/zapretui
g=/jffs/addons/zapretui
r=/tmp/zapretui
mkdir "$g"
cp /old/zapretui/index.asp /old/zapretui/zapretui.sh "$g/"
cp -R /old/zapretui/runtime "$d"
sed -i 's/^ISP_INTERFACE=.*/ISP_INTERFACE="eth4"/' "$d/nfqws2.conf"
echo youtube.com > "$d/lists/user.list"
echo exclude.org > "$d/lists/exclude.list"
echo auto.org > "$d/lists/auto.list"
echo ZUI_ALT=f11 >> "$d/nfqws2.conf"
touch "$d/nfqws2"
mkdir /proc/200 /proc/333
ln -s "$d/nfqws2" /proc/200/exe
printf '/opt/share/zapretui/nfqws2\0' >/proc/200/cmdline
cat > "$d/launcher.sh" <<'OLD'
#!/bin/sh
if [ "$1" = start ];then touch /old-up; echo 200 >/tmp/zapretui/managed.pid;else rm -f /old-up /tmp/zapretui/managed.pid;fi
OLD
"$d/launcher.sh" start
"$g/zapretui.sh" install
cd /zapretui
mkdir /proc/self
# Simulate a firmware id applet with no -u support, even if ash has a builtin.
sed -i '2i id(){ echo called >>/id-calls; cat /id-output 2>/dev/null; }' install.sh
sed -i 's|df -k|/sbin/df -k|;s|uname -m|/sbin/uname -m|;s|pidof |/sbin/pidof |g;s|chown |/sbin/chown |' install.sh
cat >cpu/aarch64 <<'CPU'
#!/bin/sh
case "$1" in
  --version|--dry-run) exit 0;;
  --daemon)
    echo "$*" >/daemon-args
    [ ! -e /fail ] || exit 1
    echo 333 >/tmp/zapretui/classic.pid
    ln -sf /opt/share/zapretui/nfqws /proc/333/exe
    echo "300 444 0 2 0 0 0 123 1" >/proc/net/netfilter/nfnetlink_queue;;
  *) exit 1;;
esac
CPU
sed -i '/ install.sh$/d' SHA256SUMS
sha256sum install.sh >> SHA256SUMS
sed -i '/cpu\/aarch64/d' SHA256SUMS
sha256sum cpu/aarch64 >> SHA256SUMS
reject_uid(){
  if sh install.sh >/uid-report 2>&1;then exit 1;fi
  grep -Fq "$1" /uid-report || { cat /uid-report;exit 1; }
  test -e /old-up
  test -e "$d/nfqws2.conf"
  test ! -e /tmp/zui-classic-install
}
reject_uid 'Cannot determine effective UID'
echo 'uid=0(admin) gid=0(root)' >/id-output
reject_uid 'Cannot determine effective UID'
echo 0 >/id-output
printf 'Name:\tsh\nUid:\t0\t1000\t0\t0\n' >/proc/self/status
reject_uid 'effective UID 1000'
rm -f /id-output /id-calls
printf 'Name:\tsh\nUid:\t0\t0\t0\t0\n' >/proc/self/status
touch /fail
if sh install.sh;then exit 1;fi
test -e /old-up && test -e "$d/nfqws2.conf" || exit 1
grep -q 'tabName: "Zapret"' /tmp/menuTree.js
rm /fail
sh install.sh
test ! -e /old-up
test ! -e "$d/nfqws2.conf"
test -e "$d/nfqws.conf"
for f in auto user exclude;do cmp "$d/lists/$f.list" /old-expected/$f.list;done
grep -q 'tabName: "Zapret 1"' /tmp/menuTree.js
grep -q 'Xray' /tmp/menuTree.js
grep -q 'echo xray' /jffs/scripts/services-start
test "$(grep -c zapretui-hook /jffs/scripts/services-start)" = 1
grep -q '"strategy":"f14"' /www/user/zapretui/state.json
grep -q '"pid":"333"' /www/user/zapretui/state.json
grep -q '"include":\["youtube.com"\]' /www/user/zapretui/state.json
test ! -e /id-calls
rm /proc/self/status
echo 0 >/id-output
echo 'tcp:ipset:27015-27030:29999' >"$d/game.conf"
sh install.sh
grep -Fxq 'tcp:ipset:27015-27030:29999' "$d/game.conf"
test -s /id-calls
echo 'Effective UID checks passed, including unavailable and non-numeric id -u'
rm -f "$r/classic.pid" /proc/333/exe
"$g/zapretui.sh" event restart_zui12345678pf14Xf11d
grep -q '"strategy":"f11d"' /www/user/zapretui/state.json
"$g/zapretui.sh" event restart_zui12345679pf14Xf01
grep -q '"result":"changed"' /www/user/zapretui/state.json
"$g/zapretui.sh" event restart_zui12345670pf11dXf23
grep -q '"result":"invalid"' /www/user/zapretui/state.json
"$g/zapretui.sh" event restart_zui12345671pf11dX1-s-1-s-1-0-0-0
grep -q '"udp":""' /www/user/zapretui/state.json
"$g/zapretui.sh" event restart_zui12345672mauto
grep -q '"mode":"auto"' /www/user/zapretui/state.json
grep -q -- '--dpi-desync-fwmark=0x20000000' /daemon-args
grep -q -- '--mark 0x20000000/0x20000000' /ipt-calls
mkdir /classic
tar -xzf /classic.tgz -C /classic
cp /classic/zapretui/runtime/launcher.sh /classic/zapretui/runtime/version "$d/"
cp /classic/zapretui/index.asp /classic/zapretui/zapretui.sh "$g/"
rm -f "$d/game.conf" "$d/game.awk"
"$g/zapretui.sh" event restart_zui12345673p1-s-1-s-1-0-0-0Xf22d
grep -q 'ZUI_ALT=f22d' "$d/nfqws.conf"
cp "$d/nfqws.conf" /expected-classic
echo '198.51.100.0/24' >"$d/lists/ipinclude.list"
echo '198.51.100.1' >"$d/lists/ipexclude.list"
sh install.sh
grep -Fxq '198.51.100.0/24' "$d/lists/ipinclude.list"
grep -Fxq '198.51.100.1' "$d/lists/ipexclude.list"
: >"$d/lists/ipinclude.list"
: >"$d/lists/ipexclude.list"
cmp "$d/nfqws.conf" /expected-classic
cmp "$d/launcher.sh" runtime/launcher.sh
grep -Fxq 'off:ipset:1024-65535:1024-65535' "$d/game.conf"
grep -q '"strategy":"f22d"' /www/user/zapretui/state.json
grep -q '"mode":"auto"' /www/user/zapretui/state.json
for f in auto user exclude;do cmp "$d/lists/$f.list" /old-expected/$f.list;done
test ! -f "$r/classic.pid"
echo 'Migration, rollback, state, menu, re-install, Classic upgrade and marks passed'
. /geosite.sh
. /bulk.sh
. /ipset.sh
. /xrayip.sh
. /game.sh
TEST
sed -i '/^touch "\$d\/nfqws2"/a cp -R "$d/lists" /old-expected' check.sh
timeout 60 unshare -rnpf -R "$stage" /bin/busybox sh /check.sh

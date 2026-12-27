#!/bin/bash
# Linux: provide a directory containing static busybox and both static QEMU binaries.
set -eu
[ "$(id -u)" != 0 ] || { echo 'Run as an ordinary user' >&2;exit 1; }
stage=$(mktemp -d /tmp/zui-check.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
mkdir "$stage/bin" "$stage/dev" "$stage/etc"
cp "$1"/{busybox,qemu-arm-static,qemu-aarch64-static} "$stage/bin/"
chmod 755 "$stage"/bin/*
cp src/strategy.awk "$stage/"
cp "dist/$(cut -d ' ' -f3 dist/SHA256SUMS)" "$stage/package.tgz"
cd "$stage"
: > dev/null
head -c 8192 /dev/urandom > dev/urandom
echo 'nobody:x:65534:65534:nobody:/:/bin/false' > etc/passwd
cat > check.sh <<'TEST'
set -eu
export PATH=/bin
/bin/busybox --install -s /bin
tar -xzf package.tgz
cd zapretui
sha256sum -c SHA256SUMS >/dev/null
for f in *.sh runtime/*.sh;do sh -n "$f";done
mkdir -p /opt/share /tmp/zapretui
d=/opt/share/zapretui
cp -R runtime "$d"
echo example.org > "$d/lists/user.list"
# Exercise the exact packaged backend and launcher under BusyBox in the empty root.
mkdir -p /proc/net/netfilter /proc/123 /sbin /usr/sbin /jffs/scripts \
  /jffs/addons/zapretui /www/user /www/require/modules
touch /proc/mounts /proc/meminfo /jffs/scripts/service-event-end
cp index.asp zapretui.sh /jffs/addons/zapretui
echo 'am_get_webui_page(){ am_webui_page=user3.asp; }' >/usr/sbin/helper.sh
printf '%s\n' '#!/bin/sh' 'case "$2" in jffs2_scripts) echo 1;;rc_support) echo am_addons;;esac' >/sbin/nvram
printf '%s\n' '#!/bin/sh' 'exit 0' >/sbin/mount
cp /sbin/mount /sbin/iptables
chmod +x /sbin/*
printf '%s\n' 'index: "menu_VPN",' '{url: "user2.asp", tabName: "X-RAY"},' '{url: "NULL", tabName: "__INHERIT__"}' >/www/require/modules/menuTree.js
for i in 1 2;do sh zapretui.sh install;done
grep -q X-RAY /tmp/menuTree.js
[ "$(grep -c zapretui-hook /jffs/scripts/service-event-end)" = 1 ]
sh zapretui.sh event 'restart zui12345678pbaseX2-s-2-d-1-1-0-0'
grep -q '"strategy":"2-s-2-d-1-1-0-0"' /www/user/zapretui/state.json
sh zapretui.sh event restart_zui12345679p2-s-2-d-1-1-0-0Xbase
cmp runtime/nfqws2.conf "$d/nfqws2.conf"
sh zapretui.sh uninstall
grep -q X-RAY /tmp/menuTree.js
[ ! -e /www/user/user3.asp ]
mv "$d/service.sh" /real
cat > "$d/service.sh" <<'STUB'
#!/bin/sh
echo "$1" >> /actions
if [ "$1" = stop ];then
  rm -f /tmp/zapretui/managed.pid
  (sleep 1; rm -f /proc/123/cmdline /proc/net/netfilter/nfnetlink_queue) &
else
  [ ! -e /proc/123/cmdline ] || exit 1
fi
STUB
chmod +x "$d/service.sh"
echo '300 2 0 0 0 0 0 0' >/proc/net/netfilter/nfnetlink_queue
if "$d/launcher.sh" restart;then exit 1;fi
[ ! -e /actions ]
echo 123 >/tmp/zapretui/managed.pid
printf '%s\0' "$d/nfqws2" >/proc/123/cmdline
"$d/launcher.sh" restart
[ "$(cat /actions)" = "$(printf 'stop\nstart')" ]
mv /real "$d/service.sh"
echo 'BusyBox registration, strategy round trip, unregistration and simulated queue release passed'
sed '/^case "\$1" in/,$d' "$d/service.sh" >/definitions
set +u
for cpu in armv7 aarch64; do
  q=qemu-arm-static
  [ "$cpu" != aarch64 ] || q=qemu-aarch64-static
  "$q" "cpu/$cpu" --version
  if "$q" "cpu/$cpu" --dry-run --invalid-zui-test-option >/output 2>&1;then exit 1;fi
  for profile in base 2-s-1-s-1-0-0-0 2-s-2-d-1-1-0-0 2-s-1-s-1-1-3-6 2-d-64-d-64-1-12-16; do
    awk -v engine=zapret2 -v op=apply -v requested="baseX$profile" -f /strategy.awk runtime/nfqws2.conf > "$d/nfqws2.conf"
    [ "$(awk -v engine=zapret2 -v op=read -f /strategy.awk "$d/nfqws2.conf")" = "$profile" ]
    . /definitions
    validate_config
    for mode in "$MODE_LIST" "$MODE_ALL" "$MODE_AUTO";do
      NFQWS_EXTRA_ARGS=$mode
      "$q" "cpu/$cpu" --dry-run $(_startup_args) >/output 2>&1 || { cat /output;exit 1; }
    done
    echo "$cpu $profile passed all modes"
  done
done
TEST
timeout 90 unshare -cnpf -R "$stage" /bin/busybox sh /check.sh

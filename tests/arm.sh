#!/bin/bash
# Linux: provide a directory containing static busybox and both static QEMU binaries.
set -eu
[ "$(id -u)" != 0 ] || { echo 'Run as an ordinary user' >&2;exit 1; }
stage=$(mktemp -d /tmp/zui-check.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
mkdir "$stage/bin" "$stage/dev" "$stage/etc"
cp "$1"/{busybox,qemu-arm-static,qemu-aarch64-static} "$stage/bin/"
chmod 755 "$stage"/bin/*
cp src/strategy.awk install.sh "$stage/"
cp "dist/$(cut -d ' ' -f3 dist/SHA256SUMS)" "$stage/package.tgz"
cd "$stage"
: > dev/null
head -c 8192 /dev/urandom > dev/urandom
echo 'nobody:x:65534:65534:nobody:/:/bin/false' > etc/passwd
cat > check.sh <<'TEST'
set -eu
export PATH=/bin
/bin/busybox --install -s /bin
rm -f /bin/mktemp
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
# Run the public bootstrap with an offline download fixture.
mkdir -p /opt/bin
cp /sbin/mount /opt/bin/opkg
cp cpu/armv7 "$d/nfqws2"
printf 'tmp / tmpfs rw 0 0\ntmp /jffs tmpfs rw 0 0\ntmp /opt tmpfs rw 0 0\n' >/proc/mounts
ln -s /proc/mounts /etc/mtab
cat > /sbin/curl <<'FETCH'
#!/bin/sh
while [ "$#" -gt 0 ] && [ "$1" != -o ];do shift;done
[ "$2" = package.tgz ] && cp /download "$2"
FETCH
chmod +x /sbin/curl
echo damaged >/download
if sh /install.sh;then exit 1;fi
cp /package.tgz /download
sh /install.sh --check
[ ! -e /www/user/user3.asp ]
cat /install.sh | sh
[ -L /www/user/user3.asp ]
[ -z "$(find /tmp -name 'zui.*')" ]
sh zapretui.sh install
hosts=$(awk 'BEGIN{for(i=1;i<=43;i++)print "video" i ".example.org"}')
data=$(printf '%s' "$hosts" | base64 | tr -d '=\n' | tr '/+' '_-')
prefix=icafefeed
index=0
while [ $((index*72)) -lt "${#data}" ];do
  part=$(printf '%s' "$data" | cut -c$((index*72+1))-$((index*72+72)))
  sh zapretui.sh event restart_zui"$(printf '%08x' $((100+index)))"c"$prefix$(printf '%04d' "$index")$part"
  grep -q '"result":"ok"' /www/user/zapretui/upload.json
  [ "$(cat "$d/lists/user.list")" = example.org ]
  index=$((index+1))
done
[ "$index" -gt 10 ]
# Simulate the OpenSSL base64 CLI in this isolated BusyBox root.
cat > /sbin/openssl <<'BASE64'
#!/bin/sh
if [ "$2" = -d ];then base64 -d;else base64 | tr -d '\n';fi
BASE64
chmod +x /sbin/openssl
sh zapretui.sh event restart_zui10000003icafefeed"$(printf '%05d' "${#data}")"
grep -q '"result":"ok"' /www/user/zapretui/state.json || { cat /www/user/zapretui/state.json;exit 1; }
[ "$(cat "$d/lists/user.list")" = "$(printf 'example.org\n%s' "$hosts")" ]
echo 'BusyBox multiline upload and append passed'
grep -q X-RAY /tmp/menuTree.js
[ "$(grep -c zapretui-hook /jffs/scripts/service-event-end)" = 1 ]
sh zapretui.sh event 'restart zui12345678pbaseX2-s-2-d-1-1-0-0'
grep -q '"strategy":"2-s-2-d-1-1-0-0"' /www/user/zapretui/state.json
sh zapretui.sh event restart_zui12345679p2-s-2-d-1-1-0-0Xbase
cmp runtime/nfqws2.conf "$d/nfqws2.conf"
sh zapretui.sh event restart_zui12345680pbaseXf09d
grep -q '"strategy":"f09d","flow":1' /www/user/zapretui/state.json
grep -q '"udp":"443,19294:19344,50000:50100"' /www/user/zapretui/state.json
sh zapretui.sh event restart_zui12345681pf09dXf21
grep -q '"result":"invalid"' /www/user/zapretui/state.json
sh zapretui.sh event restart_zui12345682pf09dXbase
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
(
  . /definitions
  create_running_config
  grep -q '^NFQUEUE_NUM=300' "$RUNFILE"
  remove_running_config
)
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
  printf 'youtube.com\ngooglevideo.com\ndiscord.media\nexample.org\n' > "$d/lists/user.list"
  for num in $(seq 1 20);do
    for suffix in '' d;do
      profile=$(printf 'f%02d%s' "$num" "$suffix")
      awk -v engine=zapret2 -v available=1 -v op=apply -v requested="baseX$profile" -f /strategy.awk runtime/nfqws2.conf > "$d/nfqws2.conf"
      [ "$(awk -v engine=zapret2 -v op=read -f /strategy.awk "$d/nfqws2.conf")" = "$profile" ]
      . /definitions
      validate_config
      for mode in "$MODE_LIST" "$MODE_ALL" "$MODE_AUTO";do
        NFQWS_EXTRA_ARGS=$mode
        args=$(_startup_args)
        case "$suffix:$args" in
          d:*discord_ip_discovery*) [ "$UDP_PORTS" = 443,19294:19344,50000:50100 ];;
          d:*|:*discord_ip_discovery*) exit 1;;
          *) [ "$UDP_PORTS" = 443 ];;
        esac
        if [ "$mode" != "$MODE_ALL" ];then
          case "$args" in *www.gstatic.com*) exit 1;;esac
          case "$profile:$args" in f05*|*youtube.com*) :;;*) exit 1;;esac
        fi
        case "$args" in *'--hostlist-exclude=/opt/share/zapretui/lists/exclude.list'*) :;;*) exit 1;;esac
        case "$args" in *'--filter-tcp=%'*|*'%LISTS%'*) exit 1;;esac
        case "$profile:$args" in f09*googlevideo.com*|f13*googlevideo.com*) :;;f09*|f13*) exit 1;;esac
        "$q" "cpu/$cpu" --dry-run $args >/output 2>&1 || { echo "$cpu $profile";cat /output;exit 1; }
      done
    done
  done
  echo "$cpu all 20 Flowseal variants passed both port settings and three modes"
  printf 'm.youtube.com\nexample.org\n' > "$d/lists/user.list"
  echo 'googlevideo.com' > "$d/lists/auto.list"
  NFQWS_EXTRA_ARGS=$MODE_LIST
  [ "$(fs_domains youtube.com,googlevideo.com)" = m.youtube.com ]
  [ -z "$(fs_domains discord.media)" ]
  NFQWS_EXTRA_ARGS=$MODE_AUTO
  [ "$(fs_domains youtube.com,googlevideo.com)" = m.youtube.com,googlevideo.com ]
  NFQWS_EXTRA_ARGS=$MODE_ALL
  [ "$(fs_domains youtube.com,googlevideo.com)" = youtube.com,googlevideo.com ]
  ZUI_ALT=f21
  if _startup_args >/output;then exit 1;fi
  unset ZUI_ALT
done
TEST
timeout 240 unshare -cnpf -R "$stage" /bin/busybox sh /check.sh

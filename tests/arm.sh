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
cd "$d"
printf 'youtube.com\ndiscord.com\ndiscord.media\nwww.speedtest.net\n' >lists/user.list
echo 'googlevideo.com' >lists/auto.list
cp nfqws.conf initial
sed '/^mkdir -p "\$R"/,$d' launcher.sh > functions
. ./functions
for cpu in armv7 aarch64;do
  case $cpu in armv7) q=qemu-arm-static;;*) q=qemu-aarch64-static;;esac
  for m in hostlist autohostlist none;do
    sed "s/MODE_FILTER=.*/MODE_FILTER=$m/" initial > seed
    for target in base 1-s-1-s-1-0-0-0 1-d-22-s-1-1-3-6 $(awk 'BEGIN{for(i=1;i<=22;i++)printf " f%02d f%02dd",i,i}');do
      awk -v op=apply -v available=1 -v requested=f14X"$target" -f strategy.awk seed >nfqws.conf
      options
      [ "$target" = "$code" ]
      case "$args" in *'<'*|*'NFQWS_OPT'*)exit 1;;esac
      case "$target:$args" in f*d:*discord,stun*) :;; f*d:*|*discord,stun*) exit 1;;esac
      if [ "$m" != none ];then case "$args" in *www.gstatic.com*) exit 1;;esac;fi
      case "$target:$m" in
        f22*:none) case "$args" in *'--hostlist-domains=speedtest.net '*) :;; *) exit 1;;esac;;
        f22*:*) case "$args" in *'--hostlist-domains=www.speedtest.net '*) :;; *) exit 1;;esac;;
        *) case "$args" in *speedtest.net*) exit 1;;esac;;
      esac
      [ "$DESYNC_MARK" = 0x20000000 ]
      "$q" /zapretui/cpu/$cpu --dry-run --qnum=300 --dpi-desync-fwmark="$DESYNC_MARK" $args >/output 2>&1 || { echo "$m $cpu $target"; cat /output;echo "$args";exit 1; }
    done
    echo "$cpu $m passed"
  done
  cp lists/user.list /small
  awk '/^@/ {sel=($1=="@google");next} sel{print}' geosite.txt >lists/user.list
  test "$(wc -l <lists/user.list)" -eq 1097
  sed 's/MODE_FILTER=.*/MODE_FILTER=hostlist/' initial >seed
  awk -v op=apply -v available=1 -v requested=f14Xf22d -f strategy.awk seed >nfqws.conf
  options
  "$q" /zapretui/cpu/$cpu --dry-run --qnum=300 --dpi-desync-fwmark="$DESYNC_MARK" $args >/output 2>&1 || { cat /output;exit 1; }
  grep -q 'Loaded 1097 hosts' /output || { cat /output;exit 1; }
  cp /small lists/user.list
  echo "$cpu nfqws loaded 1097 Google hosts"
  printf '192.0.2.0/24\n203.0.113.1\n' >lists/ipinclude.list
  echo '192.0.2.9' >lists/ipexclude.list
  for m in hostlist autohostlist none onlyip;do
    testmode=$m
    if [ "$m" = onlyip ];then testmode=hostlist;: >lists/user.list;fi
    sed "s/MODE_FILTER=.*/MODE_FILTER=$testmode/" initial > seed
    for target in base 1-d-22-s-1-1-3-6 f14 f22d;do
      awk -v op=apply -v available=1 -v requested=f14X"$target" -f strategy.awk seed >nfqws.conf
      options
      printf '%s\n' "$args" | awk -v mode="$m" 'BEGIN{RS="--new"}{
        if(!NF)next
        if(!index($0,"--ipset-exclude="))exit 1
        if(index($0,"--ipset=")){ips++;if(index($0,"--hostlist="))exit 1}
        if(index($0,"--hostlist="))domains++
        if(mode=="onlyip" && !index($0,"--ipset=") && !index($0,"discord,stun"))exit 1
      }END{if((mode=="none")!=(ips==0) || ((mode=="hostlist" || mode=="autohostlist")!=(domains>0)))exit 1}' || { echo "$m $args";exit 1; }
      "$q" /zapretui/cpu/$cpu --dry-run --qnum=300 --dpi-desync-fwmark="$DESYNC_MARK" $args >/output 2>&1 || { cat /output;exit 1; }
      grep -q ipexclude.list /output || { cat /output;exit 1; }
      if [ "$m" != none ];then grep -q ipinclude.list /output || { cat /output;exit 1; };fi
    done
  done
  grep -q 'Loaded 2 ip/subnets .*ipinclude.list' /output
  grep -q 'Loaded 1 ip/subnets .*ipexclude.list' /output
  cp /small lists/user.list
  echo 'both:ipset:1024-65535:1024-65535' >game.conf
  for target in base 1-d-22-s-1-1-3-6 $(awk 'BEGIN{for(i=1;i<=22;i++)printf " f%02d f%02dd",i,i}');do
    awk -v op=apply -v available=1 -v requested=f14X"$target" -f strategy.awk seed >nfqws.conf
    options
    [ "$game_scope" = ipset ] && [ "$game_t" != - ] && [ "$game_u" != - ] || exit 1
    case "$target" in
      f*d) [ "$game_u" = '1024-19293,19345-49999,50101-65535' ] || exit 1
           [ "$game_t" = '1024-2052,2054-2082,2084-2086,2088-2095,2097-8442,8444-65535' ] || exit 1;;
      *) [ "$game_t:$game_u" = '1024-65535:1024-65535' ] || exit 1;;
    esac
    case "$args" in *'--dpi-desync-any-protocol=1'*'ACTIVE_GAME_UDP.bin'*) :;;*) exit 1;;esac
    "$q" /zapretui/cpu/$cpu --dry-run --qnum=300 --dpi-desync-fwmark="$DESYNC_MARK" $args >/output 2>&1 || { echo "$target";cat /output;exit 1; }
  done
  echo "$cpu Game Filter profile validation passed"
  : >lists/ipinclude.list
  options
  [ "$game_t:$game_u" = '-:-' ]
  echo 'udp:all:3000:27015,30000-30004' >game.conf
  options
  [ "$game_t:$game_u" = '-:27015,30000-30004' ]
  "$q" /zapretui/cpu/$cpu --dry-run --qnum=300 $args >/output 2>&1 || { cat /output;exit 1; }
  echo 'off:ipset:1024-65535:1024-65535' >game.conf
  : >lists/ipexclude.list
  echo "$cpu IPSet profiles passed"
done
TEST
timeout 240 unshare -cnpf -R "$stage" /bin/busybox sh /check.sh

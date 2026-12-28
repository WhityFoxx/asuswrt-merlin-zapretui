#!/bin/sh
# Run from the extracted all-in-one archive. Only the GUI lives on JFFS.
set -eu
export LC_ALL=C
export PATH=/sbin:/bin:/usr/sbin:/usr/bin:/opt/bin:/opt/sbin
umask 077
# PORTABLE
cd "$(dirname "$0")"
gui=/jffs/addons/zapretui
engine=/opt/share/zapretui
stop() { echo "Install stopped: $*" >&2;exit 1; }
free_kb() { df -k "$1" | awk 'END{print $(NF-2)}'; }
need() {
  room=$(free_kb "$1")
  case "$room" in ''|*[!0-9]*) stop "Could not read space on $1";; esac
  [ "$room" -ge "$2" ] || stop "Allow at least $2 KiB free on $1"
}
if ! sha256sum -c SHA256SUMS >/dev/null 2>&1;then
  # Some Merlin builds lack sha256sum or its -c option.
  [ -s SHA256SUMS ] || stop 'Missing checksums'
  while read -r expected file;do
    actual=$(digest_file "$file") && [ -n "$actual" ] && [ "$actual" = "$expected" ] || stop "Bundle verification failed for $file"
  done < SHA256SUMS
fi
[ -r /usr/sbin/helper.sh ] && nvram get rc_support | grep -qw am_addons || stop 'Requires Merlin with add-on support'
[ "$(nvram get jffs2_scripts)" = 1 ] || stop 'Enable JFFS custom scripts in Administration > System'
[ -d /jffs/scripts ] && [ -w /jffs ] || stop 'JFFS is unavailable'
[ -x /opt/bin/opkg ] && [ -w /opt ] || stop 'Mount the Entware USB drive at /opt first'
need /jffs 512
need /opt 10240
[ ! -L "$gui" ] && [ ! -L "$engine" ] || stop 'Unexpected add-on symlink'
# Merlin's BusyBox may lack id or its -u option. Read the effective UID
# (second numeric field) from the shell's own Linux process status.
effective_uid=
if [ -r /proc/self/status ];then
  while read -r field real effective saved fs;do
    if [ "$field" = Uid: ];then effective_uid=$effective;break;fi
  done < /proc/self/status
fi
if [ -z "$effective_uid" ];then
  effective_uid=$(id -u 2>/dev/null) || effective_uid=
fi
case "$effective_uid" in
  0) :;;
  ''|*[!0-9]*) stop 'Cannot determine effective UID from /proc/self/status or id -u. No changes made.';;
  *) stop "Merlin administrator privileges required (effective UID $effective_uid). No changes made.";;
esac
for path in /opt/etc/init.d/S51nfqws2 /opt/etc/init.d/S51nfqws /opt/zapret/config /opt/etc/nfqws/nfqws.conf;do
  [ ! -e "$path" ] || stop "External Zapret found at $path. No changes made."
done
old=0
active=0
prior=nfqws2
pidfile=/tmp/zapretui/managed.pid
if [ -e "$engine" ] || [ -e "$gui" ];then
  if [ -f "$engine/nfqws.conf" ];then
    prior=nfqws
    pidfile=/tmp/zapretui/classic.pid
  fi
  for f in "$gui/zapretui.sh" "$gui/index.asp" "$engine/$prior" "$engine/$prior.conf" "$engine/launcher.sh" "$engine/lists/user.list" "$engine/lists/exclude.list" "$engine/lists/auto.list";do
    [ -f "$f" ] && [ ! -L "$f" ] || stop "Unexpected old installation at $f"
  done
  [ ! -L "$engine/lists" ] || stop 'Linked domain directory'
  grep -Fq 'zapretui-hook' "$gui/zapretui.sh" && grep -Fq '/opt/share/zapretui' "$gui/zapretui.sh" || stop 'Unknown add-on'
  if [ "$prior" = nfqws ];then
    [ ! -e "$engine/nfqws2" ] || stop 'Unexpected mixed installation'
    hash=$(digest_file "$engine/launcher.sh")
    if [ "$hash" = "$(digest_file runtime/launcher.sh)" ] && [ "$(digest_file runtime/version)" = "$(digest_file "$engine/version")" ];then
      echo 'Classic already installed. No changes made.'
      exit 0
    fi
    [ "$hash" = 207111244cf1f2ba595473ea1c521202ed61be4633a192bac90ceb03786a5054 ] ||
    [ "$hash" = 07734d8965736d04da1632540d8ec4250a6c7818272bb8ba832e610d574a559e ] ||
    [ "$hash" = 00fdcf3db6683e61eddd6cb581921113e037e33b81fb476150697a25c54fd889 ] ||
    [ "$hash" = ec2ff609f430067bb7ecfcf9e294307a5d7711c1698348432424df2d8ae9997c ] ||
      stop 'Unknown Classic launcher. Keeping your installation.'
    echo 'Updating Classic. Keeping the current strategy, mode and lists.'
  else
    [ ! -L "$engine/service.sh" ] && grep -Fq '/opt/share/zapretui/nfqws2' "$engine/service.sh" || stop 'Not a managed ZapretUI 0.3.x installation'
    [ ! -e "$engine/nfqws" ] || stop 'Unexpected mixed installation'
  fi
  old=1
fi
for name in nfqws nfqws2;do
  if pidof "$name" >/dev/null 2>&1;then
    [ "$old" = 1 ] && [ "$prior" = "$name" ] || stop "Another $name service is running"
    pid=$(cat "$pidfile" 2>/dev/null || :)
    case "$pid" in ''|*[!0-9]*) stop "Unmanaged $name process";;esac
    [ "$(pidof "$name")" = "$pid" ] && [ "$(readlink "/proc/$pid/exe")" = "$(readlink -f "$engine/$name")" ] || stop "Unexpected $name process"
    active=1
  fi
done
case "$(uname -m)" in
  aarch64|arm64) cpu=aarch64;;
  armv7*|armv8l) cpu=armv7;;
  *) stop 'Requires ARMv7 or ARM64';;
esac
wan=
if [ "$old" = 1 ];then wan=$(sed -n 's/^ISP_INTERFACE=//p' "$engine/$prior.conf" | tr -d '"');fi
if [ -z "$wan" ] || [ "$wan" = auto ];then
  wan=$(ip -4 route show default | awk '$1=="default"{for (i=2;i<NF;i++) if($i=="dev"){print $(i+1);exit}}')
fi
case "$wan" in ''|*[!a-zA-Z0-9_.-]*|tun*|tap*|wg*|br*|lo|xray*) stop 'Could not identify the physical IPv4 WAN';;esac
[ -d "/sys/class/net/$wan" ] || stop 'WAN interface is unavailable'
iptables -t mangle -nL POSTROUTING >/dev/null || stop 'Missing iptables mangle'
if [ ! -r /proc/net/netfilter/nfnetlink_queue ];then modprobe nfnetlink_queue 2>/dev/null || :;fi
[ -r /proc/net/netfilter/nfnetlink_queue ] || stop 'Missing NFQUEUE support'
mkdir -p /jffs/addons
(umask 022; mkdir -p /opt/share)
mkdir /tmp/zui-classic-install || stop 'Another installation is in progress'
stage=;flash=;backup=;changing=0
rollback(){
  echo 'Restoring the previous installation...' >&2
  if [ ! -d "$stage/new" ] && [ -x "$engine/nfqws" ] && [ -x "$engine/launcher.sh" ];then
    "$engine/launcher.sh" stop || return 1
    if [ ! -d "$flash/new" ] && [ -x "$gui/zapretui.sh" ];then "$gui/zapretui.sh" uninstall || :;fi
    mv "$engine" "$stage/failed" || return 1
  fi
  if [ ! -d "$flash/new" ] && [ -d "$gui" ];then mv "$gui" "$flash/failed" || return 1;fi
  if [ "$old" = 1 ];then
    if [ -d "$backup/engine" ];then mv "$backup/engine" "$engine" || return 1;fi
    if [ -d "$flash/old" ];then mv "$flash/old" "$gui" || return 1;fi
    if [ "$active" = 1 ] && ! pidof "$prior" >/dev/null 2>&1;then "$engine/launcher.sh" start || return 1;fi
    "$gui/zapretui.sh" install || return 1
  fi
}
cleanup(){
  code=$?
  trap - EXIT INT TERM HUP
  set +e
  if [ "$changing" = 1 ] && ! rollback;then
    echo "Manual recovery required. Retained $backup $stage $flash" >&2
    rmdir /tmp/zui-classic-install
    exit 1
  fi
  if [ -n "$stage" ];then rm -rf "$stage";fi
  if [ -n "$flash" ];then rm -rf "$flash";fi
  rmdir /tmp/zui-classic-install
  exit "$code"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
stage=$(private_dir /opt/share/.zui-classic)
flash=$(private_dir /jffs/addons/.zui-classic)
mkdir "$flash/new" "$stage/new"
cp index.asp zapretui.sh "$flash/new/"
chmod 755 "$flash/new" "$flash/new/zapretui.sh"
chmod 644 "$flash/new/index.asp"
new=$stage/new
cp -R runtime/. "$new/"
cp "cpu/$cpu" "$new/nfqws"
chmod 755 "$new" "$new/lists" "$new/blobs" "$new/nfqws" "$new/launcher.sh"
chmod 644 "$new"/blobs/* "$new/strategy.awk"
sed -i "s/^ISP_INTERFACE=.*/ISP_INTERFACE=$wan/" "$new/nfqws.conf"
"$new/nfqws" --version || stop 'CPU or USB mount cannot execute nfqws'
"$new/nfqws" --dry-run --qnum=300 --filter-tcp=443 --dpi-desync=multisplit || stop 'Engine preflight failed'
if [ "$old" = 1 ];then
  backup=$(private_dir /opt/share/zapretui-backup)
  cp -R "$gui" "$backup/gui"
  echo "Backup on USB: $backup"
  echo "Previously running: $active" > "$backup/status"
  changing=1
  "$gui/zapretui.sh" uninstall || stop 'Could not unregister old panel'
  if pidof "$prior" >/dev/null 2>&1;then stop "$prior is still active";fi
  if [ "$prior" = nfqws ];then cp "$engine/nfqws.conf" "$new/nfqws.conf";fi
  if [ "$prior" = nfqws ] && [ -f "$engine/game.conf" ];then
    [ ! -L "$engine/game.conf" ] || stop 'Linked game filter settings'
    cp "$engine/game.conf" "$new/game.conf"
  fi
  for f in user exclude auto;do cp "$engine/lists/$f.list" "$new/lists/$f.list";done
  for f in ipinclude ipexclude;do
    src="$engine/lists/$f.list"
    if [ -e "$src" ] || [ -L "$src" ];then
      [ -f "$src" ] && [ ! -L "$src" ] || stop 'Unexpected IPSet file'
      cp "$src" "$new/lists/$f.list"
    fi
  done
  mv "$gui" "$flash/old"
  mv "$engine" "$backup/engine"
fi
chmod 644 "$new"/lists/*
chown 65534:65534 "$new/lists/auto.list"
changing=1
mv "$new" "$engine"
"$engine/launcher.sh" check || stop 'Classic profile rejected'
if [ "$active" = 1 ];then
  "$engine/launcher.sh" start || stop 'Classic did not start'
  sleep 2
  "$engine/launcher.sh" status || stop 'Classic did not stay running'
fi
mv "$flash/new" "$gui"
"$gui/zapretui.sh" install || stop 'Could not register the new panel'
changing=0
echo "ZapretUI Classic 1.5.0 installed on $wan. Open VPN > Zapret 1 and refresh."
if [ "$active" = 0 ];then echo 'Service stopped. Check Included, then press Start.';fi

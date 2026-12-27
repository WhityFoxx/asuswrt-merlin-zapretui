#!/bin/sh
# Run from the extracted all-in-one archive. Only the GUI lives on JFFS.
set -eu
export LC_ALL=C
export PATH=/sbin:/bin:/usr/sbin:/usr/bin:/opt/bin:/opt/sbin
umask 077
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
sha256sum -c SHA256SUMS >/dev/null || stop 'Bundle verification failed'
[ -r /usr/sbin/helper.sh ] && nvram get rc_support | grep -qw am_addons || stop 'Requires Merlin with add-on support'
[ "$(nvram get jffs2_scripts)" = 1 ] || stop 'Enable JFFS custom scripts in Administration > System'
[ -d /jffs/scripts ] && [ -w /jffs ] || stop 'JFFS is unavailable'
[ -x /opt/bin/opkg ] && [ -w /opt ] || stop 'Mount the Entware USB drive at /opt first'
need /jffs 512
need /opt 10240
[ ! -L "$gui" ] && [ ! -L "$engine" ] || stop 'Unexpected add-on symlink'
if [ -e "$gui" ]; then
  [ -f "$gui/zapretui.sh" ] && grep -q 'zapretui-hook' "$gui/zapretui.sh" || stop 'Unknown add-on directory'
fi
fresh=0
if [ -d "$engine" ]; then
  [ -x "$engine/launcher.sh" ] && [ -x "$engine/nfqws2" ] && [ -f "$engine/nfqws2.conf" ] || stop 'Incomplete private engine'
  echo 'Keeping existing managed engine and settings.'
elif [ -x /opt/etc/init.d/S51nfqws2 ] && [ -f /opt/etc/nfqws2/nfqws2.conf ]; then
  echo 'Using the existing nfqws2-keenetic package.'
else
  for path in /opt/etc/nfqws2 /opt/etc/init.d/S51nfqws2 /opt/zapret/config /opt/usr/bin/nfqws2 /opt/bin/nfqws2;do
    [ ! -e "$path" ] || stop "Existing Zapret files at $path. Resolve manually to avoid conflicts."
  done
  if pidof nfqws >/dev/null 2>&1 || pidof nfqws2 >/dev/null 2>&1;then stop 'Another Zapret service is active';fi
  case "$(uname -m)" in
    aarch64|arm64) cpu=aarch64;;
    armv7*|armv8l) cpu=armv7;;
    *) stop 'This bundle supports ARMv7 and ARM64 routers only';;
  esac
  wan=$(ip -4 route show default 2>/dev/null | awk '$1=="default"{for (i=2;i<NF;i++) if($i=="dev"){print $(i+1);exit}}')
  if [ -z "$wan" ];then wan=$(nvram get wan0_gw_ifname);fi
  if [ -z "$wan" ];then wan=$(nvram get wan0_ifname);fi
  case "$wan" in ''|*[!a-zA-Z0-9_.-]*|tun*|tap*|wg*|wgc*|br*|lo|xray*) stop 'No unambiguous IPv4 WAN interface. Check the default route.';; esac
  [ -d "/sys/class/net/$wan" ] || stop 'WAN interface not present'
  echo "Preparing Zapret 2 for $cpu, WAN $wan"
  ( umask 022; mkdir -p /opt/share )
  stage=$(mktemp -d /opt/share/.zapretui.XXXXXX)
  cp -R runtime/. "$stage/"
  cp "cpu/$cpu" "$stage/nfqws2"
  # Services run as nobody and must be able to read their own rules and Lua sources.
  chmod 755 "$stage" "$stage/lists" "$stage/lua" "$stage/blobs"
  chmod 644 "$stage"/lists/* "$stage"/lua/* "$stage"/blobs/*
  chmod 755 "$stage/nfqws2" "$stage/launcher.sh" "$stage/service.sh"
  sed -i "s/^ISP_INTERFACE=.*/ISP_INTERFACE=\"$wan\"/" "$stage/nfqws2.conf"
  sh -n "$stage/nfqws2.conf" && sh -n "$stage/service.sh" || stop 'Invalid engine configuration'
  expected=$(sha256sum "cpu/$cpu" | awk '{print $1}')
  [ "$(sha256sum "$stage/nfqws2" | awk '{print $1}')" = "$expected" ] || stop 'Engine copy damaged'
  "$stage/nfqws2" --version || stop 'Engine cannot run on this CPU or USB mount'
  mv "$stage" "$engine"
  fresh=1
fi
mkdir -p /jffs/addons
stage=$(mktemp -d /jffs/addons/.zapretui.XXXXXX)
cp index.asp zapretui.sh "$stage/"
chmod 755 "$stage" "$stage/zapretui.sh"
chmod 644 "$stage/index.asp"
old=
if [ -d "$gui" ]; then
  old=$(mktemp -d /jffs/addons/.zapretui-old.XXXXXX)
  mv "$gui" "$old/previous"
  echo "Previous GUI saved in $old/previous"
fi
if ! mv "$stage" "$gui" || ! "$gui/zapretui.sh" install; then
  if [ -n "$old" ]; then
    if [ -d "$gui" ]; then mv "$gui" "$old/failed";fi
    mv "$old/previous" "$gui"
    "$gui/zapretui.sh" install || echo 'Re-register the previous GUI manually.'
  fi
  stop 'GUI installation failed. Engine files are retained.'
fi
echo 'Open VPN > Zapret in Merlin. Hard-refresh the page after installing.'
if [ "$fresh" = 1 ];then
  echo 'New engine installed and stopped. Add included domains, then select Start.'
fi
"$gui/zapretui.sh" resources

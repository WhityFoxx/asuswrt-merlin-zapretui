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
if [ -e "$gui" ]; then
  [ -f "$gui/zapretui.sh" ] && grep -q 'zapretui-hook' "$gui/zapretui.sh" || stop 'Unknown add-on directory'
fi
fresh=0
stage=
upgrade=
cleanup() {
  if [ -n "$stage" ] && [ -d "$stage" ];then rm -rf "$stage";fi
  if [ -n "$upgrade" ];then rm -rf "$upgrade";fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
if [ -d "$engine" ]; then
  for item in launcher.sh service.sh nfqws2;do
    [ -x "$engine/$item" ] && [ ! -L "$engine/$item" ] || stop 'Incomplete or linked private engine'
  done
  [ -f "$engine/nfqws2.conf" ] && [ ! -L "$engine/nfqws2.conf" ] || stop 'Missing or linked private configuration'
  # Update only the unmodified launcher shipped in 0.3.0.
  upgrade=$(private_dir "$engine/.upgrade")
  if [ "$(digest_file "$engine/launcher.sh")" = a8e4adf427963c6d1bd3ac964af775aaf275f9d432b52f64c2db6d8731104363 ]; then
    cp runtime/launcher.sh "$upgrade/launcher.sh"
    chmod 755 "$upgrade/launcher.sh"
  elif [ "$(digest_file runtime/launcher.sh)" != "$(digest_file "$engine/launcher.sh")" ]; then
    echo 'Custom launcher preserved. Managed restart fixes require the bundled launcher.'
  fi
  service_hash=$(digest_file "$engine/service.sh")
  if [ "$service_hash" = f1cc4425ec8ea6c3754ecd37e9e21a89cc125921c18538ec65bede5e8b59fad1 ] ||
     [ "$service_hash" = 5cba4de4000e92d786bba0fb6d43bc43d6663c2b727001f8bb4d4c54ead44c97 ];then
    cp runtime/service.sh "$upgrade/service.sh"
    chmod 755 "$upgrade/service.sh"
  elif [ "$(digest_file runtime/service.sh)" != "$(digest_file "$engine/service.sh")" ];then
    echo 'Custom service script preserved. Verify its firmware compatibility.'
  fi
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
  case "$wan" in ''|*[!a-zA-Z0-9_.-]*|tun*|tap*|wg*|br*|lo|xray*) stop 'No unambiguous IPv4 WAN interface. Check the default route.';; esac
  [ -d "/sys/class/net/$wan" ] || stop 'WAN interface not present'
  echo "Preparing Zapret 2 for $cpu, WAN $wan"
  ( umask 022; mkdir -p /opt/share )
  stage=$(private_dir /opt/share/.zapretui)
  cp -R runtime/. "$stage/"
  cp "cpu/$cpu" "$stage/nfqws2"
  # Services run as nobody and must be able to read their own rules and Lua sources.
  chmod 755 "$stage" "$stage/lists" "$stage/lua" "$stage/blobs"
  chmod 644 "$stage"/lists/* "$stage"/lua/* "$stage"/blobs/*
  chmod 755 "$stage/nfqws2" "$stage/launcher.sh" "$stage/service.sh"
  sed -i "s/^ISP_INTERFACE=.*/ISP_INTERFACE=\"$wan\"/" "$stage/nfqws2.conf"
  sh -n "$stage/nfqws2.conf" && sh -n "$stage/service.sh" || stop 'Invalid engine configuration'
  expected=$(digest_file "cpu/$cpu")
  [ -n "$expected" ] && [ "$(digest_file "$stage/nfqws2")" = "$expected" ] || stop 'Engine copy damaged'
  "$stage/nfqws2" --version || stop 'Engine cannot run on this CPU or USB mount'
  mv "$stage" "$engine"
  stage=
  fresh=1
fi
mkdir -p /jffs/addons
stage=$(private_dir /jffs/addons/.zapretui)
cp index.asp zapretui.sh "$stage/"
chmod 755 "$stage" "$stage/zapretui.sh"
chmod 644 "$stage/index.asp"
old=
if [ -d "$gui" ]; then
  old=$(private_dir /jffs/addons/.zapretui-old)
  mv "$gui" "$old/previous"
  echo "Previous GUI saved in $old/previous"
fi
if ! mv "$stage" "$gui" || ! "$gui/zapretui.sh" install; then
  if [ -n "$old" ]; then
    if [ -d "$gui" ]; then mv "$gui" "$old/failed";fi
    mv "$old/previous" "$gui"
    "$gui/zapretui.sh" install || echo 'Re-register the previous GUI manually.'
  elif [ -d "$gui" ]; then
    mv "$gui" "$stage"
  fi
  stop 'GUI installation failed. Engine files are retained.'
fi
stage=
if [ -n "$upgrade" ];then
  for item in launcher.sh service.sh;do
    if [ -f "$upgrade/$item" ];then
      mv -f "$upgrade/$item" "$engine/$item"
      echo "Managed $item updated."
    fi
  done
fi
echo 'Open VPN > Zapret in Merlin. Hard-refresh the page after installing.'
if [ "$fresh" = 1 ];then
  echo 'New engine installed and stopped. Add included domains, then select Start.'
fi
"$gui/zapretui.sh" resources

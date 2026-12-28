# Run only within migration.sh's disposable BusyBox namespace.
[ "$g" = /jffs/addons/zapretui ] && [ -f /expected-classic ] || exit 1
set -eu
cat >/sbin/openssl <<'TOOL'
#!/bin/sh
[ "$1" = base64 ] || exit 1
if [ "$2" = -d ];then base64 -d;else base64 -w 0;fi
TOOL
chmod +x /sbin/openssl
up=/www/user/zapretui/upload.json
state=/www/user/zapretui/state.json
user=$d/lists/user.list
exclude=$d/lists/exclude.list
event(){
  "$g/zapretui.sh" event "restart_zui$1"
}
preview(){
  data=$(printf '%s' "$2" | base64 -w 0 | tr '/+' '_-' | tr -d '=')
  [ "${#data}" -le 72 ]
  event "aa123456c$1""0000$data"
  event "ab123456g$1$(printf '%05d' "${#data}")"
}
printf '# old comment\r\nYouTube.com\r\n^keep.example\nuntouched.example' >"$user"
echo 'android.com' >>"$exclude"
cp "$user" /original
cp "$exclude" /original-excluded
event ab123456gi1100000000012
grep -q '"result":"changed"' "$up"
preview i11000000 'geosite:no-such-category-zz'
grep -q '"result":"unknownsite"' "$up"
preview i11000000 'geosite:../../google'
grep -q '"result":"invalid"' "$up"
preview i11000000 'geosite:geolocation-!cn'
grep -q '"result":"large"' "$up"
cmp "$user" /original
preview i11000001 'geosite:google'
grep -q '"result":"ok"' "$up" || { head -c 200 "$up";exit 1; }
grep -q '"google.com"' "$up"
grep -q '"^aicode.clients.google.com"' "$up"
grep -q '"conflicts":1' "$up"
cmp "$user" /original
echo 'external-change.net' >>"$exclude"
event 1ab00001ui11000001
grep -q '"result":"changed"' "$state"
cmp "$user" /original
cp /original-excluded "$exclude"
preview i11000002 'geosite:google
geosite:youtube
plain.example'
event 1ab00002ui11000002
grep -q '"result":"ok"' "$state"
cmp "$user.zui-backup" /original
head -c "$(wc -c </original)" "$user" >/prefix
cmp /prefix /original
grep -Fxq 'youtubei.googleapis.com' "$user"
grep -Fxq 'plain.example' "$user"
grep -Fxq '^aicode.clients.google.com' "$user"
grep -Fq '"^aicode.clients.google.com"' "$state"
[ "$(grep -iExc '^youtube\.com[[:space:]]?' "$user")" = 1 ]
! grep -Fqx 'android.com' "$user" || exit 1
! grep -Eq 'geosite:|include:|regexp:|full:|domain:|@' "$user" || exit 1
cmp /original-excluded "$exclude"
cp "$user" /merged
preview i11000003 'geosite:google'
grep -Fq '"names":[]' "$up"
cmp "$user" /merged
preview x11000004 'geosite:discord'
event 1ab00004ux11000004
grep -Fxq discord.com "$exclude"
cmp "$user" /merged
event "1ab00005d$(printf '^aicode.clients.google.com' | base64 -w 0 | tr '/+' '_-' | tr -d '=')"
! grep -Fxq '^aicode.clients.google.com' "$user" || exit 1
grep -Fxq 'google.com' "$user"
long='^subdomain.subdomain.subdomain.subdomain.subdomain.subdomain.long.example'
data=$(printf '%s' "$long" | base64 -w 0 | tr '/+' '_-' | tr -d '=')
long_upload(){
  event "aa123456ci120000000000$(printf '%s' "$data" | cut -c1-72)"
  event "aa123457ci120000000001$(printf '%s' "$data" | cut -c73-)"
}
long_upload
event "1ac00001i12000000$(printf '%05d' "${#data}")"
grep -Fqx "$long" "$user"
long_upload
event "1ac00002li12000000$(printf '%05d' "${#data}")"
! grep -Fqx "$long" "$user" || exit 1
echo "GeoSite merge, previews, stale receipts, deduplication and exact names passed ($(wc -l </merged) lines)"
echo 333 >"$r/classic.pid"
ln -s "$d/nfqws" /proc/333/exe
cat >"$d/launcher.sh" <<'STUB'
#!/bin/sh
[ "$1" = restart ] || exit 1
echo restart >>/restarts
if [ -f /fail-once ];then rm /fail-once;exit 1;fi
STUB
cp "$user" /before-restart
preview i11000006 'geosite:github'
test ! -e /restarts
touch /fail-once
event 1ab00006ui11000006
grep -q '"result":"rollback"' "$state"
cmp "$user" /before-restart
[ "$(wc -l </restarts)" -eq 2 ]
preview i11000007 'geosite:github'
event 1ab00007ui11000007
grep -q '"result":"ok"' "$state"
grep -Fxq 'github.com' "$user"
[ "$(wc -l </restarts)" -eq 3 ]
cmp "$user.zui-backup" /before-restart
echo 'GeoSite restart and rollback passed'

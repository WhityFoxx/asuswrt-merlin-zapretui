# ZapretUI Flowseal v1
# Only static, build-time profile data reaches nfqws2. Keep the existing
# inclusion policy even for the more specific YouTube and Discord rules.
fs_domains() {
  case "$NFQWS_EXTRA_ARGS" in
    "$MODE_ALL") printf '%s\n' "$1";return;;
    "$MODE_LIST") set -- "$1" /opt/share/zapretui/lists/user.list;;
    "$MODE_AUTO") set -- "$1" /opt/share/zapretui/lists/user.list /opt/share/zapretui/lists/auto.list;;
    *) return 1;;
  esac
  local roots="$1"
  shift
  awk -v roots="$roots" '
    BEGIN{n=split(roots,domains,",")}
    {
      sub(/\r$/,"");h=tolower($0)
      if(length(h)>253 || h !~ /^[a-z0-9.-]+$/)next
      for(i=1;i<=n;i++){
        r=domains[i];matchname=""
        if(h==r || (length(r)>length(h) && substr(r,length(r)-length(h))=="." h))matchname=r
        else if(length(h)>length(r) && substr(h,length(h)-length(r))=="." r)matchname=h
        if(matchname!="" && !seen[matchname]++){
          total+=length(matchname)+1
          if(total>16384)exit 1
          printf "%s%s",sep,matchname;sep=","
        }
      }
    }
  ' "$@"
}
fs_extra() {
  if [ -n "$NFQWS_ARGS_CUSTOM" ];then NFQWS_ARGS_CUSTOM="$NFQWS_ARGS_CUSTOM --new";fi
  NFQWS_ARGS_CUSTOM="$NFQWS_ARGS_CUSTOM $1"
}
fs_target() {
  [ -n "$3" ] || return 0
  local selected
  selected=$(fs_domains "$1") || return 1
  [ -n "$selected" ] || return 0
  fs_extra "--filter-tcp=$2 --hostlist-domains=$selected $MODE_ALL $3"
}
fs_select() {
  local fs_base fs_web fs_quic fs_youtube fs_video fs_media fs_voice
  local ports=80,443
  case "${ZUI_ALT%d}" in
# PROFILE_CASES
    *) return 1;;
  esac
  [ -z "$NFQWS_ARGS_CUSTOM$NFQWS_ARGS_IPSET$NFQWS_ARGS_UDP" ] || return 1
  case "$NFQWS_EXTRA_ARGS" in "$MODE_LIST"|"$MODE_AUTO"|"$MODE_ALL") :;;*) return 1;;esac
  NFQWS_BASE_ARGS="$NFQWS_BASE_ARGS $fs_base"
  case "$ZUI_ALT" in
    *d)
      # Voice discovery and STUN have no DNS hostname to match.
      fs_extra "--filter-udp=19294-19344,50000-50100 --filter-l7=discord,stun --ipset-exclude=/opt/share/zapretui/lists/ipset_exclude.list $fs_voice"
      if [ -n "$fs_media" ];then
        fs_target discord.media 2053,2083,2087,2096,8443 "$fs_media" || return 1
      else
        ports=$TCP_PORTS
      fi;;
  esac
  fs_target googlevideo.com 443 "$fs_video" || return 1
  fs_target '@YOUTUBE@' 443 "$fs_youtube" || return 1
  NFQWS_ARGS_QUIC="--filter-udp=443 $fs_quic"
  NFQWS_ARGS="--filter-tcp=$ports $fs_web"
}

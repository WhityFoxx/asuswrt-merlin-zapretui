# ZapretUI Flowseal v1
# Only static, build-time profile data reaches nfqws. Keep the existing
# inclusion policy even for the more specific YouTube and Discord rules.
fs_domains() {
  case "$mode" in
    none) printf '%s\n' "$1";return;;
    hostlist) set -- "$1" /opt/share/zapretui/lists/user.list;;
    autohostlist) set -- "$1" /opt/share/zapretui/lists/user.list /opt/share/zapretui/lists/auto.list;;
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
fs_target() {
  [ -n "$3" ] || return 0
  selected=$(fs_domains "$1") || return 1
  [ -n "$selected" ] || return 0
  add "--filter-tcp=$2 --hostlist-domains=$selected $exclude $3"
}
fs_profile() {
  case "${ZUI_ALT%d}" in
# PROFILE_CASES
    *) return 1;;
  esac
  if [ "$ZUI_ALT" != "${ZUI_ALT%d}" ]; then
    add "--filter-udp=19294-19344,50000-50100 $voice"
    if [ -n "$media" ]; then
      fs_target discord.media 2053,2083,2087,2096,8443 "$media" || return 1
    fi
  fi
  fs_target '@YOUTUBE@' 443 "$youtube" || return 1
  # In EXP the separate TLS rule also worked for the Speedtest redirect.
  # Match only names allowed by the active mode and keep all exclusions.
  case "$ZUI_ALT" in
    f22|f22d) fs_target speedtest.net 443 "$youtube" || return 1;;
  esac
  add "--filter-tcp=$tcp $hosts $web"
  add "--filter-udp=443 $plain $quic"
}

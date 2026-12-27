# Reserve a directory atomically. Cleanup callers only receive a newly created path.
private_dir() {
  i=0
  while [ "$i" -lt 12 ];do
    candidate=$1.$$.$i
    if mkdir "$candidate" 2>/dev/null;then printf '%s\n' "$candidate";return 0;fi
    i=$((i+1))
  done
  echo "Cannot create temporary directory under $1" >&2
  return 1
}
digest_file() {
  if command -v sha256sum >/dev/null 2>&1;then
    line=$(sha256sum < "$1") || return 1
    printf '%s\n' "$line" | awk '{print $1}'
  else
    line=$(openssl dgst -sha256 < "$1") || return 1
    printf '%s\n' "$line" | awk '{print $NF}'
  fi
}

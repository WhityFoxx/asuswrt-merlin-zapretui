# Input files: user request, opposite list, destination and pinned catalog.
# Emit only validated hostlist rules; status is separate from the data.
function fail(code) { error=code;exit code }
function valid(h, words,k,j) {
    sub(/^\^/,"",h)
    if(length(h)>253 || h~/[^a-z0-9.-]/ || h~/^[0-9.]+$/)return 0
    k=split(h,words,/[.]/)
    if(k<2)return 0
    for(j=1;j<=k;j++)if(words[j]=="" || length(words[j])>63 || words[j]~/^-|-$/)return 0
    return 1
}
function candidate(h, key) {
    if(!valid(h))fail(2)
    key=h;sub(/^\^/,"",key)
    if(key in blocked){conflicts++;return}
    if(key in have){duplicates++;return}
    if(key in pending){
        duplicates++
        if(h==key)pending[key]=key
        return
    }
    pending[key]=h;order[++added]=key
    if(added + used>5000)fail(5)
}
FILENAME=="-" {
    if(FNR>256)fail(5)
    if(index($0,"geosite:")==1){
        tag=substr($0,9)
        if(length(tag)>63 || tag!~/^[a-z0-9][a-z0-9_!-]*$/)fail(2)
        wanted[tag]=1
    }else{
        if(!valid($0))fail(2)
        manual[++total]=$0
    }
    next
}
FILENAME==ARGV[2] || FILENAME==ARGV[3] {
    key=tolower($0);sub(/\r$/,"",key);sub(/^\^/,"",key)
    if(FILENAME==ARGV[2])blocked[key]=1
    else{used++;have[key]=1}
    next
}
FNR==1 {
    for(j=1;j<=total;j++)candidate(manual[j])
}
/^@/ {
    if(active && remaining!=0)fail(7)
    if($0=="@end-of-catalog.") {complete=1;active=0;next}
    tag=substr($1,2)
    active=(tag in wanted)
    if(active){
        if(tag in found || NF!=3 || $2!~/^[0-9]+$/ || $3!~/^[0-9]+$/)fail(7)
        found[tag]=1;remaining=$2+0;skipped+=$3
    }
    next
}
active {remaining--;candidate($0)}
END {
    if(error)exit error
    if(!complete)exit 7
    for(tag in wanted)if(!(tag in found))exit 6
    for(j=1;j<=added;j++)print pending[order[j]]
    print added+0,duplicates+0,conflicts+0,skipped+0 > stats
}

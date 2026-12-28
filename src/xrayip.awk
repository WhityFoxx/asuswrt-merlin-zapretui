# ipv4.awk is prepended at build time. Read opposite list, destination,
# request, then the read-only ipset save and v2dat output stream.
function fail(code){error=code;exit code}
function network(h, a,i) {
    split(h,a,/[.\/]/)
    prefix=a[5]==""?32:a[5]+0
    addr=0
    for(i=1;i<=4;i++)addr=addr*256+a[i]
}
function indexkey(){return sprintf("%d:%.0f",prefix,int(addr/size[prefix]))}
function covered(table, p) {
    for(p=prefix;p>=1;p--)
        if(sprintf("%d:%.0f",p,int(addr/size[p])) in table)return 1
    return 0
}
function candidate(raw, h) {
    h=canonical(raw)
    if(h=="")fail(2)
    network(h)
    if(covered(blocked)){conflicts++;return}
    if(covered(have)){duplicates++;return}
    have[indexkey()]=1
    add[++total]=h
    if(total+used>5000)fail(5)
}
BEGIN{size[32]=1;for(i=31;i>=1;i--)size[i]=size[i+1]*2}
FILENAME==ARGV[1] || FILENAME==ARGV[2] {
    if(FILENAME==ARGV[2])used++
    sub(/\r$/,"")
    if($0=="" || /^#/)next
    h=canonical($0)
    if(h=="")fail(2)
    network(h)
    if(FILENAME==ARGV[1])blocked[indexkey()]=1
    else have[indexkey()]=1
    next
}
FILENAME==ARGV[3] {
    if(sub(/^(ipset|geoip):/,""))wanted[$0]=1
    else candidate($0)
    next
}
$1=="create" {
    setname=$2; k=tolower($2)
    if(!(k in wanted) || k!~/^xrayui_/ || $3!~/^hash:(net|ip)$/ || $0~/family inet6/)fail(9)
    found[k]=1;next
}
$1=="add" {
    if(!setname || $2!=setname || $0~/ nomatch( |$)/)fail(9)
    candidate($3);next
}
$1=="#" {
    if(left>0 || NF!=4 || $3!~/^\([0-9]+$/ || $4!="cidr)")fail(9)
    k=tolower($2)
    if(!(k in wanted) || k~/^xrayui_/)fail(9)
    found[k]=1;left=substr($3,2)+0;next
}
$0=="@complete" {done=1;next}
{
    if(NF!=1 || left<=0)fail(9)
    left--
    if(index($1,":")){skipped++;next}
    candidate($1)
}
END {
    if(error)exit error
    if(!done || left>0)exit 9
    for(k in wanted)if(!(k in found))exit 6
    for(i=1;i<=total;i++)print add[i]
    print total+0,duplicates+0,conflicts+0,skipped+0 > stats
}

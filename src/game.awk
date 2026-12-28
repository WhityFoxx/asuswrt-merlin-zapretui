# Validate one record without sourcing shell input. Split around ports already
# owned by the active Discord rules so no packet is queued a second time.
function emit(a,b) {
    if(b>=a)out=out (out?",":"") a (a==b?"":"-" b)
}
function ports(s,proto, n,i,j,lo,hi,prev,m,t,r,cut,z) {
    out=""
    n=split(s,t,",")
    if(n<1 || n>7)bad=1
    m=0
    if(profile~/^f[0-9][0-9]d$/)
        m=split(proto=="tcp"?"2053,2083,2087,2096,8443":"19294-19344,50000-50100",cut,",")
    for(i=1;i<=n;i++){
        if(t[i]!~/^[1-9][0-9]*(-[1-9][0-9]*)?$/){bad=1;return ""}
        split(t[i],r,"-")
        lo=r[1]+0;hi=(r[2]==""?lo:r[2]+0)
        if(lo<1024 || hi>65535 || lo>hi || lo<=prev){bad=1;return ""}
        prev=hi
        for(j=1;j<=m;j++){
            split(cut[j],z,"-")
            if(z[1]+0>hi)break
            if((z[2]==""?z[1]+0:z[2]+0)<lo)continue
            emit(lo,z[1]-1)
            lo=(z[2]==""?z[1]+0:z[2]+0)+1
        }
        emit(lo,hi)
    }
    return out
}
BEGIN{FS=":"}
{
    if(NR!=1 || NF!=4 || length>190 || $1!~/^(off|tcp|udp|both)$/ || $2!~/^(ipset|all)$/)bad=1
    tcp=ports($3,"tcp")
    udp=ports($4,"udp")
    record=$0
}
END{
    if(bad || NR!=1)exit 2
    if(!effective){print record;exit}
    if($1=="off" || ($2=="ipset" && !ips))tcp=udp=""
    if($1=="tcp")udp=""
    if($1=="udp")tcp=""
    print $2,(tcp?tcp:"-"),(udp?udp:"-")
}

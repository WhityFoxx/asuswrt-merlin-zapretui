# Input is a compact, versioned tuple. Build all shell option strings here.
function flow(t) { return t~/^f(0[1-9]|1[0-9]|2[0-2])d?$/ }
function valid(t, a,n) {
    if(flow(t)) return 1
    n=split(t,a,"-")
    return (n==8 && a[1]~ /^[12]$/ && a[1]==version &&
      a[2]~/^[sd]$/ && a[3]~/^([1-9]|[1-5][0-9]|6[0-4])$/ &&
      a[4]~/^[sd]$/ && a[5]~/^([1-9]|[1-5][0-9]|6[0-4])$/ &&
      a[6]~/^[01]$/ && a[7]~/^([0-9]|1[0-2])$/ && a[8]~/^([0-9]|1[0-6])$/)
}
function generate(t, a,h,s,pos,f,q,r) {
    if(flow(t)) {
        r="# ZapretUI begin " t "\nZUI_ALT=" t
        if(t~/d$/) r=r "\nTCP_PORTS=80,443,2053,2083,2087,2096,8443\nUDP_PORTS=443,19294:19344,50000:50100"
        return r "\n# ZapretUI end"
    }
    split(t,a,"-")
    h=(a[2]=="s"?"multisplit":"multidisorder")
    s=(a[4]=="s"?"multisplit":"multidisorder")
    pos=a[5] (a[6]==1?",midsld":"")
    f=a[7]+0
    q=a[8]+0
    {
        r="NFQWS_OPT=\"--filter-tcp=80 --dpi-desync=" h " --dpi-desync-split-pos=" a[3] " <HOSTLIST> --new"
        r=r "\n--filter-tcp=443 --dpi-desync=" (f?"fake,":"") s " --dpi-desync-split-pos=" pos
        if(f) r=r " --dpi-desync-fooling=badseq --dpi-desync-repeats=" f
        r=r " <HOSTLIST>"
        if(q) r=r " --new\n--filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=" q " <HOSTLIST_NOAUTO>"
        r=r "\""
    }
    return "# ZapretUI begin " t "\n" r "\n# ZapretUI end"
}
BEGIN {version=1;current="base"}
/^# ZapretUI begin / {
    if(found || NF!=4) broken=1
    current=$4
    inside=found=1
}
{
    if(inside) {
        block=block (block==""?"":"\n") $0
        if($0=="# ZapretUI end") inside=0
        next
    }
    if(/^# ZapretUI/ || found && NF) broken=1
    if(/^NFQWS_OPT=/) original++
    if(op=="apply") print
}
END {
    if(broken || inside || (found && (!valid(current) || block!=generate(current)))) exit 4
    if(op=="args"){
        if(!found || flow(current))exit 3
        r=generate(current)
        sub(/^[^\n]*\nNFQWS_OPT="/,"",r)
        sub(/"\n# ZapretUI end$/,"",r)
        gsub(/<HOSTLIST>/,hosts,r)
        gsub(/<HOSTLIST_NOAUTO>/,plain,r)
        print r;exit
    }
    if(op=="read") {print current;exit}
    if(split(requested,parts,"X")!=2) exit 2
    if(parts[1]!=current) exit 4
    t=parts[2]
    if(t=="base") exit
    if(!valid(t)) exit 2
    if(original!=1 || (flow(t) && !available))exit 3
    print generate(t)
}

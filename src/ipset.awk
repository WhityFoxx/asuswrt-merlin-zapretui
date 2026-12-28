# Validate decimal destination IPv4 and network-aligned CIDRs, without
# optional math or bitwise extensions missing from some Merlin awk builds.
function canonical(h, parts,n,oct,i,v,mask,block) {
    n=split(h,parts,"/")
    if(n>2 || (n==2 && (parts[2]!~/^[1-9][0-9]?$/ || parts[2]+0>32)))return ""
    mask=n==2?parts[2]+0:32
    if(split(parts[1],oct,/[.]/)!=4)return ""
    for(i=1;i<=4;i++){
        if(oct[i]!~/^(0|[1-9][0-9]?[0-9]?)$/ || oct[i]+0>255)return ""
        v=v*256+oct[i]
    }
    block=1
    for(i=mask;i<32;i++)block*=2
    if(v%block)return ""
    return parts[1] (mask==32?"":"/" mask)
}
function fail(code){error=code;exit code}
{
    line=$0;sub(/\r$/,"",line)
    if(FNR>5000)fail(5)
    h=canonical(line)
    if(FILENAME=="-"){
        if(h=="")fail(2)
        if(FNR>256)fail(5)
        if(h in pending)fail(3)
        pending[h]=1;append[++total]=h
        next
    }
    if(line!="" && line!~/^#/ && h=="")fail(2)
    if(h!="")count++
    if(op=="check")next
    if(h in pending)fail(FILENAME==ARGV[2]?4:3)
    if(FILENAME==ARGV[3]){
        if(FNR+total>5000)fail(5)
        print
    }
}
END{
    if(error)exit error
    if(op=="check")print count+0
    else for(i=1;i<=total;i++)print append[i]
}

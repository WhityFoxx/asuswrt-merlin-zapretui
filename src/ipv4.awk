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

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

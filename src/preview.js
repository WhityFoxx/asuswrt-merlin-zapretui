const preview=true;
const now=Math.floor(Date.now()/1000);
const sample={result:'ok',model:'RT-AX58U',engine:'classic',pid:'1842',mode:'list',wan:'eth4',tcp:'80,443',udp:'443',queue:'300',packets:'1725048',drops:'0',backlog:'2',stamp:now,
 include:['discord.com','discord.gg','discordapp.net','youtube.com','youtu.be','googlevideo.com','ytimg.com','example.org'],exclude:['icloud.com','apple.com','openai.com'],
 history:[[now-3200,'start','ok'],[now-1280,'add','ok'],[now-837,'mode','ok']]};
samples=[22,38,33,45,46,74,63,40,44,37,35,40,65,58,98,93,110,61,57,51,60,46,48,42,61,77,73,81,69,55,64].map((rate,i)=>[now-150+i*5,rate]);
sample.ipinclude=[];sample.ipexclude=[];
sample.strategy='base';
sample.game='off:ipset:1024-65535:1024-65535';
sample.flow=1;
sample.resources={total:499712,available:159744,swap:2097152,swapUsed:5120,zapret:6656,xray:42000,optFree:56421376,jffsFree:56320,footprint:520,managed:1};
const geoGroups=/* GEO_PREVIEW */{};
// Documentation addresses for the offline UI only.
const demoSets={'ipset:private':['10.0.0.0/8','172.16.0.0/12','192.168.0.0/16'],
 'ipset:XRAYUI_PROXY4':['192.0.2.31','198.51.100.11'],'ipset:XRAYUI_BYPASS4_NET':['203.0.113.0/24']};
function simulateGeo({dest,lines}){
 const ip=ipList(dest);
 const key=h=>h.replace(/^\^/,'');
 const otherKey={include:'exclude',exclude:'include',ipinclude:'ipexclude',ipexclude:'ipinclude'}[dest];
 const seen=new Set(sample[dest].map(key)),other=new Set(sample[otherKey].map(key)),add=new Map();
 let skip=0,duplicates=0,conflicts=0;
 for(const line of lines){
   const group=ip&&line.startsWith('ipset:')?{hosts:demoSets[Object.keys(demoSets).find(k=>k.toLowerCase()===line)],skip:0}:line.startsWith('geosite:')?geoGroups[line.slice(8)]:{hosts:[line],skip:0};
   if(!group||!Array.isArray(group.hosts))return {result:'unknownsite'};
   skip+=group.skip;
   for(const h of group.hosts){
     const k=key(h);
     if(other.has(k)){conflicts++;continue}
     if(seen.has(k)){duplicates++;continue}
     if(add.has(k))duplicates++;
     if(!add.has(k)||k===h)add.set(k,h);
   }
 }
 if(add.size+sample[dest].length>5000)return {result:'large'};
 return {result:'ok',job:'demo',dest,names:[...add.values()],skip,duplicates,conflicts};
}
async function send(op,arg){
 if(op==='xraysets')return {sets:Object.keys(demoSets)};
 if(op==='geopreview')return simulateGeo(arg);
 if(op==='geoapply')sample[arg.dest].push(...arg.names);
 if(op==='remove'){
   sample[arg.dest]=sample[arg.dest].filter((_,i)=>!arg.rows.has(i));
   if(arg.stop){sample.pid='';sample.packets='';sample.backlog='';sample.drops=''}
 }

 if(op!=='read')await sleep(180);
 const t=Math.floor(Date.now()/1000);
 if(op==='mode')sample.mode=arg;
 if(op==='game')sample.game=arg.after;
 if(op==='strategy'){
  sample.strategy=arg.split('X')[1];
  const voice=isFlow(sample.strategy)&&sample.strategy.endsWith('d');
  sample.tcp=voice?'80,443,2053,2083,2087,2096,8443':'80,443';
  sample.udp=voice?'443,19294:19344,50000:50100':'443';
 }
 if(['include','exclude','ipinclude','ipexclude'].includes(op))sample[op].push(...arg);
 if(op==='stop'){sample.pid='';sample.packets='';sample.backlog='';sample.drops=''}
 if(op==='start'||op==='restart'){sample.pid=String(2000+t%5000);sample.packets='0';sample.drops='0';sample.backlog='0'}
 for(const [key,add,remove] of [['include','add','del'],['exclude','omit','undo']]){
  if(op===add)sample[key].unshift(arg);
  if(op===remove)sample[key]=sample[key].filter(x=>x!==arg);
 }
 if(op!=='read')sample.history=sample.history.concat([[t,op,'ok']]).slice(-12);
 if(sample.pid&&sample.stamp<t&&op==='read'){
  sample.packets=String(+sample.packets+(t-sample.stamp)*Math.round(58+26*Math.sin(t/12)+Math.random()*18));
  sample.backlog=String(Math.floor(Math.random()*4));
 }
 sample.stamp=t;
 sample.resources.zapret=sample.pid?6656:0;
 return JSON.parse(JSON.stringify(sample));
}

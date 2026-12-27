const preview=true;
const now=Math.floor(Date.now()/1000);
const sample={result:'ok',model:'RT-AX58U',engine:'zapret2',pid:'1842',mode:'list',wan:'eth0',tcp:'80,443,1984,5222,8443',udp:'443,590:600,1400,3478:3481',queue:'300',packets:'1725048',drops:'0',backlog:'2',stamp:now,
 include:['discord.com','discord.gg','discordapp.net','youtube.com','youtu.be','googlevideo.com','ytimg.com','example.org'],exclude:['icloud.com','apple.com','openai.com'],
 history:[[now-3200,'start','ok'],[now-1280,'add','ok'],[now-837,'mode','ok']]};
samples=[22,38,33,45,46,74,63,40,44,37,35,40,65,58,98,93,110,61,57,51,60,46,48,42,61,77,73,81,69,55,64].map((rate,i)=>[now-150+i*5,rate]);
sample.strategy='base';
sample.flow=1;
sample.resources={total:499712,available:159744,swap:2097152,swapUsed:5120,zapret:6656,xray:42000,optFree:56421376,jffsFree:56320,footprint:520,managed:1};
async function send(op,arg){
 if(op!=='read')await sleep(180);
 const t=Math.floor(Date.now()/1000);
 if(op==='mode')sample.mode=arg;
 if(op==='strategy'){
  sample.strategy=arg.split('X')[1];
  const voice=isFlow(sample.strategy)&&sample.strategy.endsWith('d');
  sample.tcp=voice?'80,443,2053,2083,2087,2096,8443':'80,443';
  sample.udp=voice?'443,19294:19344,50000:50100':'443';
 }
 if(op==='include'||op==='exclude')sample[op].push(...arg);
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

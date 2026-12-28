const preview=false;
function nonce(){
 return Array.from(crypto.getRandomValues(new Uint8Array(4)),x=>x.toString(16).padStart(2,'0')).join('');
}
function encodeData(value){
 return btoa(value).replace(/\+/g,'-').replace(/\//g,'_').replace(/=/g,'');
}
async function send(op,arg){
 if(op==='geoapply')return exchange(op,arg.job);
 const longDelete=(op==='del'||op==='undo')&&arg.length>63;
 if(['include','exclude','ipinclude','ipexclude','game'].includes(op)||op==='geopreview'||op==='remove'||longDelete){
  const geo=op==='geopreview';
  const dest=geo||op==='remove'?arg.dest:longDelete?(op==='del'?'include':'exclude'):op;
  const lines=geo?arg.lines:op==='remove'?[arg.payload]:op==='game'?[arg.before,arg.after]:longDelete?[arg]:arg;
  const job=nonce(),encoded=encodeData(lines.join('\n'));
  const parts=encoded.match(/.{1,72}/g);
  for(const [i,part] of parts.entries()){
   notify((op==='game'?'Sending Game Filter':geo?(ipList(dest)?'Reading Xray sets':'Resolving GeoSite'):op==='remove'?'Sending selection':longDelete?'Removing domain':'Sending '+lines.length+' entries')+' · '+(i+1)+' of '+parts.length);
   const ack=await exchange('chunk',codes[dest]+job+String(i).padStart(4,'0')+part);
   if(ack.result!=='ok')return {...state,result:ack.result};
  }
  if(geo||op==='remove'||longDelete)return exchange(longDelete?'longdel':op,codes[dest]+job+String(encoded.length).padStart(5,'0'));
  notify(op==='game'?'Saving Game Filter…':'Saving '+lines.length+' entries…');
  return exchange(op,job+String(encoded.length).padStart(5,'0'));
 }
 return exchange(op,arg&&!['mode','strategy'].includes(op)?encodeData(arg):arg);
}
async function exchange(op,data){
 const id=nonce();
 const token='restart_zui'+id+codes[op]+data;
 if(token.length>105)throw Error('Event too long');
 window.httpApi.nvramSet({action_mode:'apply',rc_service:token},()=>{});
 // Never retry a mutation automatically. Wait for its own acknowledgement.
 const chunk=op==='chunk'||op==='geopreview'||op==='xraysets',path=chunk?'upload':'state';
 const deadline=Date.now()+(op==='read'?9000:op==='chunk'?15000:60000);
 while(Date.now()<deadline){
  await sleep(chunk?350:op==='read'?420:800);
  const controller=new AbortController();
  const timer=setTimeout(()=>controller.abort(),Math.min(4000,Math.max(1,deadline-Date.now())));
  try{
   const rsp=await fetch('/user/zapretui/'+path+'.json?t='+Date.now(),{cache:'no-store',credentials:'same-origin',signal:controller.signal});
   if(rsp.status===401||rsp.status===403)break;
   if(!rsp.ok)continue;
   const snapshot=await rsp.json();
   if(snapshot.id===id)return snapshot;
   if(op!=='read'&&snapshot.last===id&&snapshot.lastResult)return {...snapshot,result:snapshot.lastResult};
  }catch{ /* Retry only the status read after a transient failure. */ }
  finally{clearTimeout(timer)}
 }
 throw Error('No matching response');
}

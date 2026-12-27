const preview=false;
async function send(op,arg){
 const id=Array.from(crypto.getRandomValues(new Uint8Array(4)),x=>x.toString(16).padStart(2,'0')).join('');
 const data=arg&&!['mode','strategy'].includes(op)?btoa(arg).replace(/\+/g,'-').replace(/\//g,'_').replace(/=/g,''):arg;
 const token='restart_zui'+id+codes[op]+data;
 window.httpApi.nvramSet({action_mode:'apply',rc_service:token},()=>{});
 // Never retry a mutation automatically. Wait for its own acknowledgement.
 const deadline=Date.now()+(op==='read'?9000:60000);
 while(Date.now()<deadline){
  await sleep(op==='read'?420:800);
  const controller=new AbortController();
  const timer=setTimeout(()=>controller.abort(),Math.min(4000,Math.max(1,deadline-Date.now())));
  try{
   const rsp=await fetch('/user/zapretui/state.json?t='+Date.now(),{cache:'no-store',credentials:'same-origin',signal:controller.signal});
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

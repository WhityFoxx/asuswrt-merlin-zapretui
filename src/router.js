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
  const rsp=await fetch('/user/zapretui/state.json?t='+Date.now(),{cache:'no-store',credentials:'same-origin'});
  if(!rsp.ok)continue;
  const snapshot=await rsp.json();
  if(snapshot.id===id||(op!=='read'&&snapshot.last===id))return snapshot;
 }
 throw Error('No matching response');
}

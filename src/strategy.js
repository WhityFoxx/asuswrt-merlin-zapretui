labels.strategy='Apply strategy';codes.strategy='p';
errors.unsupported='Unsupported configuration. Check the original strategy, Lua library and required blobs.';
let draftKey='',editorLocked=true;
function presets(){
 const v=state.engine==='classic'?'1':'2';
 return {split:v+'-s-1-s-1-0-0-0',mixed:v+'-s-2-d-1-1-0-0',fake:v+'-s-1-s-1-1-3-6'};
}
function strategyName(code){
 if(code==='base')return 'Original configuration';
 if(!code||code==='unavailable')return 'Unavailable';
 for(const [key,val] of Object.entries(presets()))if(val===code)return document.querySelector('#zui [data-preset="'+key+'"] strong').textContent;
 return 'Custom strategy';
}
function validTuple(code){
 return typeof code==='string' && code[0]===presets().split[0] && /^[12]-[sd]-([1-9]|[1-5]\d|6[0-4])-[sd]-([1-9]|[1-5]\d|6[0-4])-[01]-([0-9]|1[0-2])-([0-9]|1[0-6])$/.test(code);
}
function draft(){
 const fields=['httpMethod','httpPos','tlsMethod','tlsPos','mid','tlsFake','quic'];
 return [presets().split[0],...fields.map(id=>id==='mid'?Number($(id).checked):$(id).value)].join('-');
}
function loadDraft(code){
 const [,h,hp,t,tp,m,f,q]=(validTuple(code)?code:presets().split).split('-');
 $('httpMethod').value=h;$('tlsMethod').value=t;
 $('httpPos').value=hp;$('tlsPos').value=tp;$('mid').checked=m==='1';
 $('tlsFake').value=f;$('quic').value=q;
 updateDraft();
}
function generate(code){
 const [v,hm,hp,tm,tp,m,f,q]=code.split('-');
 const h=hm==='s'?'multisplit':'multidisorder',s=tm==='s'?'multisplit':'multidisorder',pos=tp+(m==='1'?',midsld':'');
 if(v==='2'){
  let out='NFQWS_ARGS="--filter-tcp=80,443 --filter-l7=http,tls\n--payload=http_req --lua-desync='+h+':pos='+hp+'\n--payload=tls_client_hello';
  if(+f)out+=' --lua-desync=fake:blob=tls_clienthello:tcp_seq=10000:repeats='+f;
  out+=' --lua-desync='+s+':pos='+pos+'"';
  if(+q)out+='\nNFQWS_ARGS_QUIC="--filter-udp=443 --filter-l7=quic --payload=quic_initial --lua-desync=fake:blob=quic_initial:repeats='+q+'"';
  return out;
 }
 let out='NFQWS_OPT="--filter-tcp=80 --dpi-desync='+h+' --dpi-desync-split-pos='+hp+' <HOSTLIST> --new\n--filter-tcp=443 --dpi-desync='+(+f?'fake,':'')+s+' --dpi-desync-split-pos='+pos;
 if(+f)out+=' --dpi-desync-fooling=badseq --dpi-desync-repeats='+f;
 out+=' <HOSTLIST>';
 if(+q)out+=' --new\n--filter-udp=443 --dpi-desync=fake --dpi-desync-repeats='+q+' <HOSTLIST_NOAUTO>';
 return out+'"';
}
function updateDraft(){
 const code=draft(),valid=validTuple(code);
 text('generated',valid?generate(code):'Use positions 1–64, TLS repeats 0–12 and QUIC repeats 0–16.');
 for(const el of all('[data-preset]'))el.setAttribute('aria-pressed',presets()[el.dataset.preset]===code);
 $('applyStrategy').disabled=editorLocked||!valid||code===state.strategy;
 $('saveProfile').disabled=editorLocked||!valid;
 $('deleteProfile').disabled=editorLocked||!$('saved').value;
}
function strategyControls(disabled){
 editorLocked=disabled||!state||!(state.strategy==='base'||validTuple(state.strategy));
 $('editor').disabled=editorLocked;
 for(const el of all('[data-preset],#saved,#discard'))el.disabled=editorLocked;
 $('restore').disabled=editorLocked||state.strategy==='base';
 if(state)updateDraft();
}
function storeKey(){return 'zapretui.profiles.'+state.engine}
function savedProfiles(){
 try{
  const arr=JSON.parse(localStorage.getItem(storeKey())||'[]');
  return arr.filter(p=>p&&typeof p.name==='string'&&validTuple(p.code)).slice(0,40);
 }catch{return []}
}
function populate(selected=''){
 const sel=$('saved');sel.replaceChildren(new Option('Saved in this browser',''));
 for(const p of savedProfiles())sel.add(new Option(p.name,p.name));
 sel.value=selected;
}
function writeProfiles(entries,selected){
 try{localStorage.setItem(storeKey(),JSON.stringify(entries));populate(selected);updateDraft()}
 catch{notify('Browser storage is unavailable.',true)}
}
function renderStrategy(){
 const key=state.engine+':'+state.strategy;
 if(draftKey!==key){
  draftKey=key;populate();loadDraft(state.strategy);
 }
 text('activeStrategy',strategyName(state.strategy));text('currentProfile',strategyName(state.strategy));
 const classic=state.engine==='classic';
 text('engineLabel',classic?'Zapret · nfqws':state.engine==='missing'?'Offline':'Zapret 2 · nfqws2');
 text('quicHint',classic?'0 disables the UDP profile':'0 keeps original UDP rules');
 text('strategyHint',state.strategy==='unavailable'?'Review the configuration over SSH. The managed section may have changed.':
  'Positions count bytes from the start. Set TLS repeats to zero to disable decoys. '+(classic?'Applying replaces all NFQWS_OPT profiles with the rules below.':'Applying limits the main TCP profile to HTTP and TLS on ports 80 and 443. Positive QUIC repeats also replace the UDP 443 profile.')+' Firewall ports stay unchanged.');
}
$('openStrategy').onclick=()=>tab('strategy');
$('editor').oninput=()=>{$('saved').value='';updateDraft()};
all('[data-preset]').forEach(el=>el.onclick=()=>{$('saved').value='';loadDraft(presets()[el.dataset.preset])});
$('discard').onclick=()=>{$('saved').value='';loadDraft(state.strategy)};
$('restore').onclick=()=>request('strategy',state.strategy+'Xbase');
$('strategyForm').onsubmit=e=>{
 e.preventDefault();
 if(!editorLocked&&validTuple(draft())&&draft()!==state.strategy)request('strategy',state.strategy+'X'+draft());
};
$('saved').onchange=()=>{
 const hit=savedProfiles().find(p=>p.name===$('saved').value);
 if(hit)loadDraft(hit.code);else updateDraft();
};
$('saveProfile').onclick=()=>{
 const name=(prompt('Name this strategy for this browser (up to 40 characters).',$('saved').value)||'').trim();
 if(!name)return;
 if(name.length>40)return notify('Use a name up to 40 characters.',true);
 const entries=savedProfiles(),others=entries.filter(p=>p.name!==name);
 if(entries.length!==others.length&&!confirm('Replace the saved strategy “'+name+'”?'))return;
 if(others.length>=40)return notify('Delete one of the 40 saved strategies first.',true);
 writeProfiles([...others,{name,code:draft()}],name);
};
$('deleteProfile').onclick=()=>{
 const name=$('saved').value;
 if(name&&confirm('Delete “'+name+'” from this browser?'))writeProfiles(savedProfiles().filter(p=>p.name!==name),'');
};

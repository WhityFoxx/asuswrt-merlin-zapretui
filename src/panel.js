(()=>{
'use strict';
const panel=document.getElementById('zui'), $=id=>panel.querySelector('#'+id), all=selector=>panel.querySelectorAll(selector);
const text=(id,value)=>{$(id).textContent=value};
const icons={
 game:'M8 6h8c3 0 4 2 5 6l1 5c0 3-3 3-5 1l-2-2H9l-2 2c-2 2-5 2-5-1l1-5c1-4 2-6 5-6z M6 11h5 M8.5 8.5v5 M15 12h1 M17 10h1',
 net:'M9 3h6v5H9z M12 8v4 M5 16v-4h14v4 M2 16h6v5H2z M16 16h6v5h-6z',
 upload:'M12 16V3m-5 5 5-5 5 5M4 16v5h16v-5',
 sync:'M20 5v6h-6 M4 19v-6h6 M20 11a8 8 0 0 0-14-4 M4 13a8 8 0 0 0 14 4',
 dashboard:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
 globe:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M3 12h18 M12 3q-8 9 0 18q8-9 0-18',
 log:'M3 12h4l3-8 4 16 3-8h4',
 filter:'M3 7h3m4 0h11 M3 17h11m4 0h3 M6 5h4v4H6z M14 15h4v4h-4z',
 chip:'M5 5h14v14H5z M9 9h6v6H9z M9 2v3m6-3v3M9 19v3m6-3v3M2 9h3m-3 6h3m14-6h3m-3 6h3',
 download:'M12 3v12m-5-5 5 5 5-5M4 16v5h16v-5',
 stop:'M6 6h12v12H6z',start:'M7 4v16l13-8z'
};
function icon(el,name){
 const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg'),p=document.createElementNS(ns,'path');
 for(const [k,v] of Object.entries({width:17,height:17,viewBox:'0 0 24 24',fill:'none',stroke:'currentColor','stroke-width':1.7,'stroke-linecap':'round','stroke-linejoin':'round','aria-hidden':true}))svg.setAttribute(k,v);
 p.setAttribute('d',icons[name]);svg.append(p);el.prepend(svg);
}
all('[data-icon]').forEach(el=>icon(el,el.dataset.icon));
const labels={start:'Start service',stop:'Stop service',restart:'Restart service',mode:'Change mode',add:'Include domain',omit:'Exclude domain',del:'Remove inclusion',undo:'Remove exclusion'};
const descriptions={list:'Process included domains or destination IPs. Exclusions take priority.',all:'Process matching traffic for every domain except exclusions.',auto:'Use included domains and IPs and let the engine learn additional blocked hosts.',custom:'Custom filter detected. Mode editing is disabled to preserve your settings.'};
const errors={missing:'No supported service detected. Mount Entware or install a supported Zapret engine first.',disabled:'Enable NFQWS_ENABLE=1 in the classic Zapret configuration first.',invalid:'Invalid request or unsupported entry.',duplicate:'Entry already listed.',conflict:'Remove this entry from the other list first.',large:'This list is too large to edit here.',changed:'Configuration changed. Refresh and retry.',readonly:'The list or configuration is missing, linked or read-only.',custom:'This custom configuration cannot be edited here.',write:'Could not save. Check free space and permissions.',rollback:'Restart failed. Restored the previous configuration and service.',recovery:'Automatic recovery failed. Check the service and its .zui-backup file over SSH.',service:'Service action failed. Check /tmp/zapretui/service.log on the router.'};
const codes={read:'q',start:'s',stop:'t',restart:'r',mode:'m',add:'a',omit:'b',del:'d',undo:'e'};
Object.assign(codes,{include:'i',exclude:'x',chunk:'c',geopreview:'g',geoapply:'u',longdel:'l'});
Object.assign(labels,{include:'Include domains',exclude:'Exclude domains',geoapply:'Import GeoSite',longdel:'Remove domain'});
const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
Object.assign(codes,{remove:'k',ipinclude:'j',ipexclude:'y',xraysets:'v'});
labels.geoapply='Import list';
errors.xraymissing='Cannot read the requested Xray set. Load Xray sets to check availability.';
Object.assign(labels,{ipinclude:'Include IPs',ipexclude:'Exclude IPs'});
const ipList=key=>key==='ipinclude'||key==='ipexclude';
const destination=key=>({include:'Included',exclude:'Excluded',ipinclude:'IPSet · Included',ipexclude:'IPSet · Excluded'})[key];
const noun=(key,n)=>ipList(key)?(n===1?'entry':'entries'):(n===1?'domain':'domains');
labels.remove='Remove domains';
const selected=new Set();
let matches=[];
let state,busy=false,list='include',page=0,dirty=false,previous=null,samples=[],offline=false,editing=false;
// TRANSPORT
// STRATEGIES
// GAME_EDITOR
errors.empty='Include a domain or IP before starting in hostlist mode.';
errors.lastdomain='The active filters changed. Refresh before removing the last domain or IP.';
errors.unknownsite='Unknown GeoSite list. Check the tag, for example geosite:google.';
errors.catalog='The bundled GeoSite catalog is missing or incomplete.';
function renderResources(s){
 const r=s.resources;
 $('memoryCard').hidden=!r;
 if(!r)return;
 const size=n=>n>=1048576?(n/1048576).toFixed(1)+' GiB':n>=1024?(n/1024).toFixed(1)+' MiB':n+' KiB';
 text('memCaption',preview?'Simulated values':r.total?size(r.total)+' usable RAM':'Memory');
 text('memZapret',r.zapret?size(r.zapret):s.pid?'—':'Stopped');
 text('memXray',r.xray?size(r.xray):'Not detected');
 text('memAvailable',r.available?size(r.available):'—');
 text('memSwap',r.swap?size(r.swapUsed):'Inactive');
 text('storageLine',[(r.managed?'Engine on USB '+size(r.footprint):''),'/opt free '+size(r.optFree),'JFFS free '+size(r.jffsFree),'Swap total '+size(r.swap)].filter(Boolean).join('   ·   '));
 $('firstDomain').hidden=!(r.managed&&s.mode==='list'&&!s.include.length&&!s.ipinclude.length);
}
$('firstDomain').onclick=()=>{choose('include');$('host').focus()};
function notify(msg,warn=false){
 text('notice',msg);$('notice').hidden=!msg;$('notice').className=warn?'warn':'';
}
function tab(name){
 if(!editing&&!$('notice').classList.contains('warn'))notify('');
 for(const el of all('[data-tab]'))el.setAttribute('aria-selected',el.dataset.tab===name);
 for(const id of ['home','strategy','domains','activity'])$(id).hidden=(name==='ipset'?'domains':name)!==id;
}
function confirmChange(op,arg){
 notify('');
 $('removeDetails').hidden=op!=='remove';$('removeDetails').open=false;
 text('removeNames','');text('yes','Confirm');$('yes').classList.toggle('destructive',op==='remove');
 text('question',Array.isArray(arg)?'Add '+arg.length+' '+noun(op,arg.length)+' to '+destination(op)+'?':labels[op]+(arg?' · '+arg:'')+'?');
 if(op==='geoapply')text('question','Add '+arg.names.length+' new '+noun(list,arg.names.length)+' to '+destination(list)+'?');
 if(op==='strategy') text('question',arg.endsWith('Xbase')?'Restore the original packet strategy?':'Apply '+strategyName(arg.split('X')[1])+'?');
 text('reason',op==='stop'?'Filtering will stop until the service starts again.':op==='start'?'Start the installed service using its saved configuration.':state.pid?'This will restart Zapret and may briefly interrupt connections.':'Changes take effect when the service next starts.');
 if(op==='strategy'&&/^f\d\dd$/.test(arg.split('X')[1]))$('reason').append(' Extra Discord ports will be queued. Voice and STUN traffic on those ports cannot use domain lists.');
 if(op==='game'){
   text('question',gameMode==='off'?'Turn off Game Filter?':'Apply Game Filter · '+gameLabels[gameMode]+'?');
   if(gameMode!=='off')$('reason').append(' '+$('gameNote').textContent);
 }
 if(op==='remove'){
   const n=arg.names.length,dest=destination(arg.dest);
   text('reviewLabel',ipList(arg.dest)?'Review IP addresses':'Review domains');
   text('question',arg.all?'Clear '+dest+' ('+n+')?':'Remove '+(n===1?arg.names[0]:n+' '+noun(arg.dest,n))+ ' from '+dest+'?');
   const effect=arg.stop?'Zapret will stop because Hostlist only needs a domain or IP. Add entries and start it again when ready.':$('reason').textContent;
   text('reason',(arg.all?'This removes all entries across all pages, regardless of search. ':arg.hidden?arg.hidden+' selected outside the current page. ':'')+effect);
   text('removeNames',arg.names.join('\n'));
   text('yes',arg.stop?'Stop Zapret & clear':arg.all?'Clear list':'Remove selected');
 }
 const box=$('confirm');box.returnValue='cancel';
 return new Promise(resolve=>{box.onclose=()=>resolve(box.returnValue==='yes');box.showModal()});
}
function controls(){
 const disabled=!state||offline||editing||state.engine==='missing';
 for(const id of ['add','restart','toggle','mode','apply'])$(id).disabled=disabled;
 if(!disabled){
   $('restart').disabled=!state.pid;
   $('mode').disabled=state.mode==='custom';
   $('apply').disabled=$('mode').disabled||$('mode').value===state.mode;
 }
 for(const btn of all('#list button,#list input,#deselect,#removeSelected'))btn.disabled=disabled;
 $('selectMatches').disabled=disabled||!matches.length;
 $('clearList').disabled=disabled||!state?.[list]?.length;
 for(const btn of all('[data-list],#host,#importHosts,#clearHosts,#keepHosts'))btn.disabled=editing||readingFile;
 if(readingFile||geoDraft&&!geoDraft.names.length)$('add').disabled=true;
 $('loadSets').disabled=disabled||busy||readingFile;
 $('insertSet').disabled=$('setChoice').disabled=disabled||busy||readingFile||!$('setChoice').value.startsWith('ipset:');
 $('refresh').disabled=busy;
 strategyControls(disabled);
 gameControls(disabled);
}
async function request(op='read',arg=''){
 if(busy&&!editing&&op!=='read'){
   while(busy)await sleep(60);
   if(offline)return;
 }
 if(busy||$('confirm').open)return;
 if(op!=='read'&&!await confirmChange(op,arg))return;
 busy=true;editing=op!=='read';controls();
 if(editing)notify('Waiting for the router…');
 try{
  const fresh=await send(op,arg);
  if(editing||offline)notify('');
  offline=false;
  if(editing){
   const code=fresh.result;
   if(op==='geoapply')resetGeo();
   if(code==='ok'){
    notify(labels[op]+' · Done');
    if(op==='remove'){
      selected.clear();$('list')._sig=null;
      if(arg.all){$('search').value='';page=0}
      notify('Removed '+arg.names.length+' from '+destination(arg.dest)+'.'+(arg.stop?' Zapret stopped.':''));
    }
    if(op==='mode')dirty=false;
    if(op==='strategy')draftKey='';
    if(['add','omit','include','exclude','ipinclude','ipexclude','geoapply'].includes(op)){
      if(op==='geoapply')notify('Added '+arg.names.length+' '+noun(list,arg.names.length)+' to '+destination(list)+'.');
      $('host').value='';$('search').value='';page=0;drafts[list]='';$('list')._sig=null;
      if(Array.isArray(arg))notify('Added '+arg.length+' '+noun(op,arg.length)+' to '+destination(op)+'.');
    }
   }else{if(op==='geoapply')reviewHosts();notify(errors[code]||'Router rejected the change.',true)}
  }
  state=fresh;render();
 }catch(err){
   offline=true;
   notify('Router did not confirm the request. Refresh before retrying. Check the Merlin session and service-event-end hook.',true);
   text('time','Data unavailable');text('sample','Offline');text('loading','Waiting for a router response');
 }finally{busy=false;editing=false;controls()}
}
const num=n=>n===''?'—':Number(n).toLocaleString('en-US');
const time=t=>new Date(Number(t)*1000).toLocaleTimeString('en-GB');
function graph(){
 const s=state;
 if(!s.pid||s.packets===''||previous&&previous.pid!==s.pid){samples=[];previous=null}
 if(s.pid&&s.packets!==''){
  if(previous&&s.stamp>previous.stamp){
   const dt=s.stamp-previous.stamp;
   if(+s.packets>=+previous.packets&&dt<45)samples.push([s.stamp,Math.round((s.packets-previous.packets)/dt)]);
   else samples=[];
  }
  previous=s;samples=samples.filter(([t])=>s.stamp-t<=150);
 }
 const top=Math.max(1,...samples.map(p=>p[1]))*1.1;
 const points=samples.map(([t,h])=>[715-(s.stamp-t)*4.73,118-h/top*108]);
 const line=points.length?'M'+points.map(pt=>pt.join(',')).join(' L'):'';
 $('curve').setAttribute('d',line);
 $('area').setAttribute('d',line?line+' L715,118 L'+points[0][0]+',118 Z':'');
 $('tip').setAttribute('cy',points.at(-1)?.[1]||118);
 $('tip').style.display=points.length?'':'none';
 text('rate',num(samples.at(-1)?.[1]??''));
 text('empty',points.length?'':!s.pid?'Service inactive':s.packets===''?'No active NFQUEUE counter':'Waiting for another sample…');
 text('range','2 min 30 s ago');text('sample',preview?'Simulated data':'Sampled every 5 s');
 for(const id of ['queue','backlog','drops'])text(id,s.engine==='missing'?'—':num(s[id]));
 text('counter',s.pid?num(s.packets):'—');
}
function element(type,str){const el=document.createElement(type);el.textContent=str;return el}
function item(name){
 const row=element('div','');row.className='item';row.append(element('span',name));return row;
}
function showSelection(){
 const count=matches.reduce((n,i)=>n+Number(selected.has(i)),0);
 $('outsideSearch').hidden=count===selected.size;
 text('outsideSearch',(selected.size-count)+' selected outside this search. Remove selected includes those entries.');
 $('selectMatches').checked=count>0&&count===matches.length;
 $('selectMatches').indeterminate=count>0&&count<matches.length;
 text('selectLabel',$('search').value.trim()?'Select all matches ('+matches.length+')':'Select all');
 $('deselect').hidden=$('removeSelected').hidden=!selected.size;
 text('removeSelected','Remove selected ('+selected.size+')');
 for(const box of all('#list input'))box.checked=selected.has(Number(box.value));
}
function removeRows(rows){
 if(busy||!rows.size||offline)return;
 const lines=state[list],names=lines.filter((_,i)=>rows.has(i));
 if(!names.length||names.length!==rows.size)return;
 const clear=names.length===lines.length;
 const stop=clear&&((list==='include'&&!state.ipinclude.length)||(list==='ipinclude'&&!state.include.length))&&state.mode==='list'&&!!state.pid;
 const mask=new Uint8Array(Math.ceil(lines.length/4));
 for(const i of rows)mask[i>>2]|=1<<(i%4);
 const bits=clear?'all':'x'+Array.from(mask,x=>x.toString(16)).join('');
 const payload=[state[list+'Revision'],names.length,stop?'s':'n',bits].join(':');
 const hidden=names.length-matches.slice(page*10,page*10+10).filter(i=>rows.has(i)).length;
 request('remove',{dest:list,names,all:clear,stop,payload,rows:new Set(rows),hidden});
}
$('selectMatches').onchange=e=>{
 for(const i of matches)if(e.target.checked)selected.add(i);else selected.delete(i);
 showSelection();
};
$('deselect').onclick=()=>{selected.clear();showSelection()};
$('removeSelected').onclick=()=>removeRows(selected);
$('clearList').onclick=()=>removeRows(new Set(state[list].keys()));
function renderList(){
 const lines=state[list],query=$('search').value.trim().toLowerCase();
 matches=Array.from(lines.keys()).filter(i=>lines[i].includes(query));
 reviewHosts();
 const end=Math.max(0,Math.ceil(matches.length/10)-1);
 page=Math.max(0,Math.min(end,page));
 const ip=ipList(list);
 all('.seg button').forEach(el=>el.classList.toggle('active',(ip?'ip':'')+el.dataset.list===list));
 text('listTitle',ip?'IPSet · IPv4 destinations':'Domain lists');
 text('entryLabel',ip?'IPv4, CIDR & Xray sets':'Domains & GeoSite');
 $('xrayTools').hidden=!ip;
 text('geoSummary',ip?'Review IP addresses and networks':'Preview hostlist');
 $('domainHelp').hidden=ip;$('ipHelp').hidden=!ip;
 $('host').placeholder=ip?'ipset:private\n192.0.2.10\n198.51.100.0/24':'geosite:google\ngeosite:discord\nexample.com';
 $('search').placeholder=ip?'Search IPs or networks':'Search domains';
 $('search').setAttribute('aria-label',$('search').placeholder);
 text('keepHosts',ip?'Keep only new IPs':'Keep only new domains');
 text('which',ip?(list==='ipexclude'?'Skip these destinations in all profiles.':state.mode==='all'?'All domains is active. IP inclusions are saved but do not restrict traffic.':'Match these destinations in addition to included domains on the active web ports.'):list==='include'?'Domains to process in hostlist and auto modes.':'Domains to leave untouched in all standard modes.');
 text('total',matches.length+' '+noun(list,matches.length));
 $('list').replaceChildren();
 for(const i of matches.slice(page*10,page*10+10)){
  const host=lines[i],row=element('div',''),btn=element('button','Remove');
  row.className='item';
  const label=element('label',''),box=document.createElement('input');
  box.type='checkbox';box.value=i;box.setAttribute('aria-label','Select '+host);
  box.onchange=()=>{if(box.checked)selected.add(i);else selected.delete(i);showSelection()};
  label.append(box,element('span',host));row.append(label);
  btn.setAttribute('aria-label','Remove '+host);
  btn.onclick=()=>removeRows(new Set([i]));row.append(btn);
  $('list').append(row);
 }
 if(!matches.length)$('list').append(element('p',lines.length?'No matching entries.':'This list is empty.'));
 showSelection();
 $('pager').hidden=end===0;$('prev').disabled=!page;$('next').disabled=page===end;text('page',page+1+' / '+(end+1));
 controls();
}
function render(){
 state.ipinclude??=[];state.ipexclude??=[];
 const s=state,up=!!s.pid,missing=s.engine==='missing';
 renderStrategy();
 renderGame();
 renderResources(s);
 $('loading').hidden=true;$('content').hidden=false;
 text('device',(s.model||'ASUS')+'  /  Merlin');
 text('health',missing?'Engine not found':up?'Service running':'Service stopped');
 $('led').closest('.card').classList.toggle('off',!up);
 text('service',missing?'Mount Entware and check the installation':'Zapret 1 · nfqws v72.13'+(up?'  /  PID '+s.pid:''));
 text('toggle',up?'Stop':'Start');icon($('toggle'),up?'stop':'start');$('toggle').classList.toggle('primary',!up);
 if(missing)notify(errors.missing,true);
 else if($('notice').textContent===errors.missing)notify('');
 if(!dirty||s.mode==='custom')$('mode').value=s.mode;
 text('description',descriptions[$('mode').value]);
 text('inc',s.include.length+'  ›');text('exc',s.exclude.length+'  ›');
 text('time','Updated '+time(s.stamp));
 graph();
 const signature=JSON.stringify([s.include,s.exclude,s.ipinclude,s.ipexclude,s.mode]);
 if($('list')._sig!==signature){selected.clear();resetGeo();$('list')._sig=signature;renderList()}
 $('details').replaceChildren();
 for(const [name,value] of Object.entries({'Service':missing?'Not installed':'Zapret 1 · bundled runtime','Interface':s.wan,'TCP ports':s.tcp,'UDP ports':s.udp,'Filter mode':s.mode,'Queue':s.packets===''?'Unavailable':'Connected'})){
  $('details').append(element('dt',name),element('dd',value||'—'));
 }
 $('events').replaceChildren();
 if(s.gameEffective){
   const [scope,t,u]=s.gameEffective.split(' ');
   for(const [name,value] of [['Game filter',$('activeGame').textContent],['Game TCP',t],['Game UDP',u]]){
    if(value!=='-')$('details').append(element('dt',name),element('dd',value));
   }
 }
 for(const [stamp,action,result] of [...s.history].reverse()){
  const row=item(time(stamp)+' · '+labels[action]);
  row.append(element('span',result==='ok'?'Success':result));$('events').append(row);
 }
 if(!s.history.length)$('events').append(element('p','No changes recorded.'));
}
function valid(value){
 const h=value.replace(/^\^/,'');
 return h.length<=253&&h.includes('.')&&!/^[0-9.]+$/.test(h)&&h.split('.').every(x=>x.length<=63&&/^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/.test(x));
}
function parseIP(line){
 const [addr,prefix='32',...extra]=line.split('/');
 const octets=addr.split('.');
 if(extra.length||!/^[1-9]\d?$/.test(prefix)||+prefix>32||octets.length!==4||
    octets.some(o=>!/^(0|[1-9]\d{0,2})$/.test(o)||+o>255))return '';
 const value=octets.reduce((n,x)=>n*256+Number(x),0);
 if(value%2**(32-Number(prefix)))return '';
 return prefix==='32'?addr:line;
}
const drafts={include:'',exclude:'',ipinclude:'',ipexclude:''};
let readingFile=false,geoDraft=null;
function resetGeo(){
 geoDraft=null;$('geoResult').hidden=true;$('geoDetails').open=false;text('geoNames','');
}
function reviewHosts(){
 const ip=ipList(list);
 const other=new Set(state[{include:'exclude',exclude:'include',ipinclude:'ipexclude',ipexclude:'ipinclude'}[list]]);
 const seen=new Set(state[list]),names=[],problems=[],tags=new Set();
 let duplicates=0;
 const input=$('host').value;
 for(const [i,line] of input.split(/\r\n?|\n/).entries()){
   let host=ip?line.split('#')[0].trim():line.trim().toLowerCase().replace(/\\\./g,'.').replace(/\\$/,'');
   if(!host||host.startsWith('#')||/^\x60{1,3}$/.test(host))continue;
   if(ip){
     if(/^(ipset|geoip):[a-z0-9][a-z0-9.!_-]{0,62}$/i.test(host)){
       tags.add(host.toLowerCase().replace(/^geoip:/,'ipset:'));continue
     }
     host=parseIP(host);
     if(!host){problems.push('Line '+(i+1)+' needs IPv4, a network (/1 to /32) or ipset:tag.');continue}
   }
   if(/^geosite:[a-z0-9][a-z0-9_!-]{0,62}$/.test(host))tags.add(host);
   else if(!ip&&!valid(host))problems.push('Line '+(i+1)+' needs a plain domain, ^exact.name or geosite:tag.');
   else if(other.has(host))problems.push('Line '+(i+1)+' is in the other list.');
   else if(seen.has(host))duplicates++;
   else{names.push(host);seen.add(host)}
 }
 const lines=[...tags,...names];
 const limit=lines.length>256?'Add up to 256 new entries at once.':seen.size>5000?'The list would exceed 5,000 entries.':
   lines.join('\n').length>16384?'Use at most 16 KiB of input per batch.':'';
 const status=(tags.size?tags.size+(ip?' Xray ':' GeoSite ')+(tags.size===1?'list':'lists')+(names.length?' + '+names.length+' '+noun(list,names.length):''):names.length+' new')+
  (duplicates?' · '+duplicates+' duplicate'+(duplicates===1?'':'s')+' skipped':'');
 text('hostReport',!input.trim()?(ip?'One per line. Use ipset:tag or geoip:tag.':'One per line. Try geosite:google or example.com.'):limit||status+(problems.length?' · '+problems.length+' to review. '+problems[0]:''));
 $('hostReport').classList.toggle('warn',!!limit||!!problems.length);
 $('clearHosts').hidden=!input;
 $('keepHosts').hidden=!lines.length||!problems.length;
 const n=geoDraft?geoDraft.names.length:names.length;
 text('add',tags.size&&!geoDraft?'Preview import':geoDraft&&!n?'Nothing to add':n?'Add '+n+' '+noun(list,n):ip?'Add IPs':'Add domains');
 return {names,lines,tags,problem:limit||problems[0]};
}
async function previewGeo(lines){
 if(busy||offline)return;
 const ip=ipList(list);
 editing=busy=true;controls();notify(ip?'Reading Xray sets…':'Resolving GeoSite lists…');
 try{
   const info=await send('geopreview',{dest:list,lines});
   if(ip&&info.result==='unknownsite')return notify('Unknown Xray tag. Load Xray sets and choose an available name.',true);
   if(info.result!=='ok')return notify(errors[info.result]||'Unable to read lists.',true);
   if(!Array.isArray(info.names)||!info.names.every(ip?parseIP:valid))throw Error('Invalid preview');
   geoDraft=info;
   text('geoTitle',info.names.length+' new '+noun(list,info.names.length)+' for '+destination(list));
   text('geoCounts',info.duplicates+' duplicates · '+info.conflicts+' in other list · '+info.skip+(ip?' IPv6 entries skipped':' unsupported rules skipped'));
   text('geoNames',info.names.join('\n'));
   $('geoDetails').hidden=!info.names.length;
   $('geoResult').hidden=false;reviewHosts();notify('');
 }catch{notify('Preview failed. Check the router connection and retry.',true)}
 finally{editing=busy=false;controls()}
}
function setHosts(value){
 resetGeo();
 if($('host').value!==value)$('host').value=value;
 drafts[list]=value;reviewHosts();controls();if(!offline)notify('');
}

$('loadSets').onclick=async()=>{
 if(busy||offline)return;
 editing=busy=true;controls();notify('Reading XrayUI list names…');
 const select=$('setChoice');
 select.replaceChildren(element('option','No sets loaded'));
 try{
   const info=await send('xraysets','');
   const names=info.sets.filter(n=>/^ipset:[a-z0-9][a-z0-9.!_-]{0,62}$/i.test(n));
   if(!names.length)return notify('No sets found. Check XrayUI geodata, v2dat and active IPv4 sets.',true);
   select.replaceChildren(...names.map(n=>element('option',n)));
   text('setHint',names.length+' available on this router. Import copies IPv4 entries once. Xray stays running.');
   notify('');
 }catch{notify('Could not read Xray sets. Check the router connection.',true)}
 finally{editing=busy=false;controls()}
};
$('insertSet').onclick=()=>{
 if(!ipList(list)||$('insertSet').disabled)return;
 setHosts([$('host').value.trimEnd(),$('setChoice').value].filter(Boolean).join('\n'));
 $('host').focus();
};
$('host').oninput=()=>setHosts($('host').value);
$('clearHosts').onclick=()=>setHosts('');
$('keepHosts').onclick=()=>setHosts(reviewHosts().lines.join('\n'));
$('importHosts').onclick=()=>$('hostsFile').click();
$('hostsFile').onchange=async()=>{
 const file=$('hostsFile').files[0];$('hostsFile').value='';
 if(!file||editing||readingFile)return;
 if(file.size>1048576)return notify('Choose a text file no larger than 1 MiB.',true);
 readingFile=true;controls();
 try{
   const value=await file.text();
   if(!value.trim()||value.includes('\0'))return notify('Choose a UTF-8 text file with one entry per line.',true);
   setHosts([$('host').value.trimEnd(),value].filter(Boolean).join('\n'));
 }catch{notify('Unable to read this file.',true)}
 finally{readingFile=false;controls()}
};
function choose(key){
 if(editing||readingFile)return;
 selected.clear();resetGeo();list=key;page=0;$('search').value='';$('host').value=drafts[list];tab(ipList(list)?'ipset':'domains');renderList();
}
all('[data-tab]').forEach(el=>el.onclick=()=>{
 const key=el.dataset.tab;
 if((key==='ipset'||key==='domains')&&((key==='ipset')!==ipList(list)))choose(key==='ipset'?'ipinclude':'include');
 else tab(key);
});
all('[data-list]').forEach(el=>el.onclick=()=>choose((ipList(list)&&el.closest('.seg')?'ip':'')+el.dataset.list));
$('manage').onclick=()=>choose('include');
$('mode').onchange=()=>{dirty=$('mode').value!==state.mode;text('description',descriptions[$('mode').value]);controls()};
$('refresh').onclick=()=>request();
$('restart').onclick=()=>request('restart');
$('toggle').onclick=()=>request(state.pid?'stop':'start');
$('apply').onclick=()=>request('mode',$('mode').value);
$('prev').onclick=()=>{page--;renderList()};
$('next').onclick=()=>{page++;renderList()};
$('search').oninput=()=>{page=0;renderList()};
$('addForm').onsubmit=e=>{
 e.preventDefault();
 if(readingFile||editing)return;
 const {names,lines,tags,problem}=reviewHosts();
 if(problem)return notify(problem,true);
 if(tags.size)return geoDraft?request('geoapply',geoDraft):previewGeo(lines);
 if(!names.length)return notify('No new entries to add.',true);
 if(ipList(list))request(list,names);
 else if(names.length===1&&names[0].length<=63)request(list==='include'?'add':'omit',names[0]);
 else request(list,names);
};
$('export').onclick=()=>{
 const link=document.createElement('a');
 link.href=URL.createObjectURL(new Blob([state[list].join('\n')+'\n'],{type:'text/plain'}));
 link.download='zapret-'+list+'.txt';link.click();setTimeout(()=>URL.revokeObjectURL(link.href),5000);
};
$('demo').hidden=!preview;
request();
setInterval(()=>{if(!document.hidden&&!offline&&!$('home').hidden)request()},5000);
})();

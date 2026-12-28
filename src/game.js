labels.game='Game Filter';codes.game='h';
const gameLabels={off:'Off',tcp:'TCP',udp:'UDP',both:'TCP + UDP'};
const defaultPorts='1024-65535';
let gameMode='off',gameBase='',gameLocked=true;
function gamePorts(id){
 const ranges=$(id).value.split(',').map(x=>x.trim());
 if(ranges.length>7)return '';
 let previous=0;
 for(const r of ranges){
  if(!/^[1-9]\d{3,4}(-[1-9]\d{3,4})?$/.test(r))return '';
  const [a,b=a]=r.split('-').map(Number);
  if(a<1024||a<=previous||b<a||b>65535)return '';
  previous=b;
 }
 return ranges.join(',');
}
function gameValue(){
 return [gameMode,$('gameScope').value,gamePorts('gameTCP'),gamePorts('gameUDP')].join(':');
}
function loadGame(){
 gameBase=state.game||'';
 const [mode,scope,t,u]=gameBase.split(':');
 gameMode=mode||'off';
 $('gameScope').value=scope||'ipset';
 $('gameTCP').value=t||defaultPorts;
 $('gameUDP').value=u||defaultPorts;
}
function gameControls(disabled){
 gameLocked=disabled||!state?.game;
 for(const btn of all('[data-game]')){
  btn.disabled=gameLocked;
  btn.setAttribute('aria-pressed',btn.dataset.game===gameMode);
 }
 const off=gameMode==='off';
 const restricted=$('gameScope').value==='ipset';
 const wait=restricted&&!state?.ipinclude?.length;
 $('gameScope').disabled=gameLocked||off;
 $('gameTCP').disabled=gameLocked||off||gameMode==='udp';
 $('gameUDP').disabled=gameLocked||off||gameMode==='tcp';
 $('gameDefaults').disabled=gameLocked||off;
 $('gameReset').disabled=gameLocked||gameValue()===gameBase;
 const invalid=!gamePorts('gameTCP')||!gamePorts('gameUDP');
 $('gameApply').disabled=gameLocked||invalid||gameValue()===gameBase;
 let note=off?'No extra ports. Existing web and Discord settings stay in effect.':
  wait?'Waiting for IPSet → Included. No game ports will be queued until you add an IPv4 address or network.':
  (restricted?'Only destinations in IPSet → Included use game rules.':'All public destinations on these ports are in scope, including non-game traffic.')+
  ' Main LAN only. IP exclusions apply. Domain lists do not apply. Broad ranges may increase CPU load.';
 if(!off&&/^f\d\dd$/.test(state?.strategy))note+=' Dedicated Discord ports take priority.';
 if(invalid)note='Check both port lists. Use 1024–65535 in ascending order, without overlaps.';
 if(!state?.game)note='Game Filter settings unavailable. Refresh the router panel.';
 text('gameNote',note);
 $('gameNote').classList.toggle('warn',invalid||!off&&(!restricted||wait));
}
function renderGame(){
 if(gameBase!==state.game)loadGame();
 const [mode,scope]=gameBase.split(':');
 const waiting=mode!=='off'&&scope==='ipset'&&!state.ipinclude.length;
 const title=!mode?'Unavailable':gameLabels[mode]+(waiting?' · Waiting for IPSet':'');
 text('activeGame',title);text('gameSaved','Saved · '+title);
 const name=isFlow(state.strategy)?flowProfiles[state.strategy.slice(0,3)].name:'General';
 text('gameProfile','Game rules use Flowseal '+name+'. Apply a packet strategy above to change the profile.');
}
for(const btn of all('[data-game]'))btn.onclick=()=>{
 gameMode=btn.dataset.game;
 if(!gamePorts('gameTCP'))$('gameTCP').value=gameBase.split(':')[2];
 if(!gamePorts('gameUDP'))$('gameUDP').value=gameBase.split(':')[3];
 gameControls(gameLocked);
};
for(const id of ['gameTCP','gameUDP','gameScope'])$(id).oninput=()=>gameControls(gameLocked);
$('gameDefaults').onclick=()=>{$('gameTCP').value=$('gameUDP').value=defaultPorts;gameControls(gameLocked)};
$('gameReset').onclick=()=>{loadGame();gameControls(gameLocked)};
$('gameApply').onclick=()=>request('game',{before:gameBase,after:gameValue()});
$('openGame').onclick=()=>{tab('strategy');$('gameCard').scrollIntoView({block:'center'})};

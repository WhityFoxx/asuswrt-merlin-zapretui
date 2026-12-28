// Load the exact ASP from the tarball. Fake only the Merlin assets, POST and response.
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const assert=require('node:assert/strict');
const {execFileSync}=require('node:child_process');
const html=execFileSync('tar',['-xOf','dist/zapretui-1.5.0.tar.gz','zapretui/index.asp'],{encoding:'utf8'});
assert(!html.includes('const preview=true'));
(async()=>{
 const browser=await chromium.launch();
 try{
 const page=await browser.newPage();
 page.setDefaultTimeout(7500);
 const errors=[],calls=[];
 let failRead=true,partAck,job,body64='';
 page.on('pageerror',err=>errors.push(err));
 const state={game:'off:ipset:1024-65535:1024-65535',id:'initial',last:'none',stamp:1,model:'RT-AX58U',result:'ok',engine:'classic',pid:'222',mode:'list',queue:'200',packets:'1002',backlog:'0',drops:'0',include:[],exclude:[],history:[]};
 state.strategy='base';state.includeRevision='a'.repeat(64);state.excludeRevision='b'.repeat(64);
 state.ipinclude=[];state.ipexclude=[];state.ipincludeRevision='c'.repeat(64);state.ipexcludeRevision='d'.repeat(64);
 const keys={i:'include',x:'exclude',j:'ipinclude',y:'ipexclude'};
 await page.route('**/*',async r=>{
  const u=new URL(r.request().url());
  assert.equal(u.hostname,'router.test');
  if(u.pathname==='/user3.asp')return r.fulfill({contentType:'text/html',body:html});
  if(u.pathname==='/user/zapretui/upload.json')return r.fulfill({json:partAck});
  if(u.pathname==='/user/zapretui/state.json'){
    if(failRead){failRead=false;return r.abort('failed')}
    return r.fulfill({json:state});
  }
  if(u.pathname==='/applyapp.cgi'){
    const body=JSON.parse(decodeURIComponent(r.request().postData()));
    const token=body.rc_service;
    assert.equal(body.action_mode,'apply');assert.match(token,/^restart_zui[0-9a-f]{8}[qmapcixgukjyvh]/);
    assert(token.length<=105);
    if(token[19]==='v'){
      partAck={id:token.slice(11,19),result:'ok',sets:['ipset:test','ipset:XRAYUI_PROXY4']};
      return r.fulfill({json:{}});
    }
    if(token[19]==='c'){
      const seq=Number(token.slice(29,33));
      if(seq===0){job=token.slice(20,29);body64=''}
      assert.equal(token.slice(20,29),job);
      assert.equal(body64.length,seq*72);
      body64+=token.slice(33);
      partAck={id:token.slice(11,19),result:'ok'};
      return r.fulfill({json:{}});
    }
    if(token[19]==='g'){
      assert.equal(token.slice(20,29),job);
      assert.equal(+token.slice(29),body64.length);
      const ip=job[0]==='y';
      assert.equal(Buffer.from(body64,'base64url').toString(),ip?'ipset:test\nipset:xrayui_proxy4':'geosite:google');
      partAck={id:token.slice(11,19),result:'ok',job,names:ip?['203.0.113.0/25','203.0.113.244']:['google.com','^accounts.google.com'],skip:1,duplicates:2,conflicts:1};
      return r.fulfill({json:{}});
    }
    if(token[19]==='k'){
      assert.equal(token.slice(20,29),job);
      assert.equal(+token.slice(29),body64.length);
      const dest=keys[job[0]];
      const [rev,count,stop,mask]=Buffer.from(body64,'base64url').toString().split(':');
      assert.equal(rev,state[dest+'Revision']);
      assert.equal(stop,'n');
      const before=state[dest].length;
      state[dest]=mask==='all'?[]:state[dest].filter((_,i)=>!(parseInt(mask[1+(i>>2)],16)&(1<<(i%4))));
      assert.equal(before-state[dest].length,+count);
    }
    if(token[19]==='u'){
      assert.equal(token.slice(20),job);
      state[keys[job[0]]].push(...partAck.names);
    }
    if(token[19]==='h'){
      assert.equal(token[19]+token.slice(20,28),job);
      assert.equal(+token.slice(28),body64.length);
      const [old,after]=Buffer.from(body64,'base64url').toString().split('\n');
      assert.equal(state.game,old);state.game=after;
    }
    if(keys[token[19]]){
      assert.equal(token[19]+token.slice(20,28),job);
      assert.equal(+token.slice(28),body64.length);
      state[keys[token[19]]].push(...Buffer.from(body64,'base64url').toString().split('\n'));
    }
    if(token[19]==='p')state.strategy=token.slice(20).split('X')[1];
    calls.push(token[19]);state.id=token.slice(11,19);state.stamp+=5;
    if(token[19]==='m'){
      state.mode=token.slice(20);
      state.last=state.id;state.id='initial';state.lastResult='ok';
      state.history=[['1','strategy','invalid']];
      failRead=true;
    }
    if(token[19]==='a')state.include.push(Buffer.from(token.slice(20),'base64url').toString());
    return r.fulfill({json:{}});
  }
  const body=u.pathname==='/js/httpApi.js'?'window.show_menu=()=>{};window.httpApi={nvramSet:data=>fetch("/applyapp.cgi",{method:"POST",body:encodeURIComponent(JSON.stringify(data))})}':'';
  return r.fulfill({contentType:u.pathname.endsWith('.css')?'text/css':'application/javascript',body});
 });
 await page.goto('http://router.test/user3.asp');
 await page.waitForSelector('#toggle');
 assert.equal(await page.textContent('#health'),'Service running');
 await page.click('#openStrategy');await page.click('[data-preset=fake]');
 assert(await page.isHidden('#flowBar'));
 const generated=await page.inputValue('#generated');
 assert.match(generated,/--dpi-desync=fake,multisplit/);
 await page.fill('#generated',generated.replace('split-pos=1,midsld','split-pos=4,midsld'));
 assert.equal(await page.inputValue('#tlsPos'),'4');
 await page.click('#applyStrategy');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#notice').textContent.includes('Done'));
 assert.equal(state.strategy,'1-s-1-s-4-1-3-6');
 await page.click('[data-tab=home]');
 await page.selectOption('#mode','all');await page.click('#apply');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#notice').textContent.includes('Done'));
 await page.click('#manage');await page.fill('#host','test.net');await page.click('#add');await page.click('#yes');
 await page.waitForSelector('[aria-label="Remove test.net"]');
 assert.equal(state.mode,'all');assert.deepEqual(state.include,['test.net']);assert.deepEqual(errors,[]);
 assert.equal(calls.filter(x=>x==='m').length,1);
 const fs=require('node:fs');
 const names=process.env.ZUI_HOSTS?fs.readFileSync(process.env.ZUI_HOSTS,'utf8').trim().split(/\r?\n/):Array.from({length:43},(_,i)=>'video'+i+'.example.org');
 await page.fill('#host','TEST.NET\n'+names.join('\\\n').replace(/\./g,'\\.')+'\n'+names[0]);
 assert.match(await page.textContent('#hostReport'),/43 new.*2 duplicates/);
 await page.click('#add');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#notice').textContent.includes('Added 43'),null,{timeout:25000});
 assert.deepEqual(state.include,['test.net',...names]);assert.equal(calls.filter(x=>x==='i').length,1);
 await page.fill('#search','no.matches');
 const download=page.waitForEvent('download');await page.click('#export');
 const file=await download;
 assert.equal(file.suggestedFilename(),'zapret-include.txt');
 assert.equal(fs.readFileSync(await file.path(),'utf8'),state.include.join('\n')+'\n');
 await page.click('.seg [data-list=exclude]');
 await page.setInputFiles('#hostsFile',{name:'input.txt',mimeType:'text/plain',buffer:Buffer.from('first.example\r\nsecond.example\r\n')});
 await page.waitForFunction(()=>document.querySelector('#hostReport').textContent.includes('2 new'));
 await page.click('#add');await page.click('#yes');
 await page.waitForSelector('[aria-label="Remove second.example"]');
 assert.deepEqual(state.exclude,['first.example','second.example']);assert.deepEqual(errors,[]);
 await page.fill('#host','Geosite:GOOGLE');await page.click('#add');
 await page.waitForSelector('#geoResult');
 assert.deepEqual(state.exclude,['first.example','second.example']);
 assert.match(await page.textContent('#geoCounts'),/2 duplicates.*1 in other/);
 await page.click('#add');await page.click('#yes');
 await page.waitForSelector('[aria-label="Remove ^accounts.google.com"]');
 assert.deepEqual(state.exclude,['first.example','second.example','google.com','^accounts.google.com']);
 await page.check('[aria-label="Select ^accounts.google.com"]');
 await page.check('[aria-label="Select first.example"]');
 await page.click('#removeSelected');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#notice').textContent.includes('Removed 2'));
 assert.deepEqual(state.exclude,['second.example','google.com']);
 await page.fill('#search','google');
 await page.click('#clearList');assert.match(await page.textContent('#question'),/Clear Excluded \(2\)/);
 await page.click('#yes');await page.waitForSelector('#clearList:disabled');
 await page.waitForSelector('#refresh:enabled');
 assert.deepEqual(state.exclude,[]);assert.equal(state.include.length,44);
 await page.click('.seg [data-list=include]');
 await page.fill('#search','video');await page.check('#selectMatches');
 await page.click('#removeSelected');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#notice').textContent.includes('Removed 43'));
 assert.deepEqual(state.include,['test.net']);
 await page.click('[data-tab=ipset]');
 await page.fill('#host','192.0.2.1/32\n198.51.100.0/24');await page.click('#add');await page.click('#yes');
 await page.waitForSelector('[aria-label="Remove 198.51.100.0/24"]');
 assert.deepEqual(state.ipinclude,['192.0.2.1','198.51.100.0/24']);
 const ipDownload=page.waitForEvent('download');await page.click('#export');
 const ipFile=await ipDownload;assert.equal(ipFile.suggestedFilename(),'zapret-ipinclude.txt');
 assert.equal(fs.readFileSync(await ipFile.path(),'utf8'),'192.0.2.1\n198.51.100.0/24\n');
 await page.click('.seg [data-list=exclude]');await page.fill('#host','198.51.100.2');
 await page.click('#add');await page.click('#yes');await page.waitForSelector('[aria-label="Remove 198.51.100.2"]');
 await page.click('#clearList');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#total').textContent==='0 entries');
 assert.deepEqual(state.ipexclude,[]);assert.equal(state.ipinclude.length,2);assert.deepEqual(state.include,['test.net']);
 await page.click('#loadSets');await page.waitForSelector('#insertSet:enabled');
 await page.fill('#host','geoip:TEST');
 await page.selectOption('#setChoice','ipset:XRAYUI_PROXY4');await page.click('#insertSet');
 await page.click('#add');await page.waitForSelector('#geoResult');
 assert.deepEqual(state.ipexclude,[]);
 assert.match(await page.textContent('#geoCounts'),/1 IPv6/);
 await page.click('#add');assert.match(await page.textContent('#question'),/IPSet · Excluded/);
 await page.click('#yes');await page.waitForSelector('[aria-label="Remove 203.0.113.0/25"]');
 assert.deepEqual(state.ipexclude,['203.0.113.0/25','203.0.113.244']);
 assert.deepEqual(state.include,['test.net']);
 Object.assign(state,{engine:'classic',strategy:'base',flow:1});
 await page.click('#refresh');await page.waitForSelector('#refresh:enabled');
 await page.click('[data-tab=strategy]');await page.selectOption('#flowChoice','f14');
 await page.click('#applyStrategy');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#activeStrategy').textContent==='General');
 assert.equal(state.strategy,'f14');
 await page.check('#flowDiscord');await page.click('#applyStrategy');
 assert.match(await page.textContent('#reason'),/STUN/);
 await page.click('#yes');await page.waitForFunction(()=>document.querySelector('#activeStrategy').textContent==='General + Discord');
 assert.equal(state.strategy,'f14d');
 await page.click('[data-game=udp]');await page.fill('#gameUDP','27010-27100, 30740');
 await page.click('#gameApply');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#activeGame').textContent==='UDP');
 assert.equal(state.game,'udp:ipset:1024-65535:27010-27100,30740');
 assert.equal(state.strategy,'f14d');
 await page.click('#restore');await page.click('#yes');
 await page.waitForFunction(()=>document.querySelector('#activeStrategy').textContent==='Original configuration');
 assert.equal(state.strategy,'base');assert.deepEqual(errors,[]);
 console.log('Packaged ASP OK with mock Merlin API, events:',calls);
 }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1})

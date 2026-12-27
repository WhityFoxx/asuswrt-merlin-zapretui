const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const assert=require('node:assert/strict');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
(async()=>{
 const browser=await chromium.launch();
 try{
 const p=await browser.newPage({viewport:{width:1100,height:940}});
 const errors=[];p.on('pageerror',err=>errors.push(err));p.setDefaultTimeout(4500);
 await p.goto(pathToFileURL(path.resolve('dist/Preview.html')).href);
 await p.waitForSelector('#toggle');
 assert.equal(await p.textContent('#memZapret'),'6.5 MiB');
 assert.equal(await p.textContent('#memXray'),'41.0 MiB');
 await p.screenshot({path:'dist/Overview.png',fullPage:true});
 const act=async sel=>{await p.click(sel);await p.click('#yes');await p.waitForFunction(()=>document.querySelector('#notice').textContent.includes('Done'))};
 await act('#toggle');assert.equal(await p.textContent('#health'),'Service stopped');
 assert.equal(await p.textContent('#memZapret'),'Stopped');
 await act('#toggle');assert.equal(await p.textContent('#health'),'Service running');
 await p.click('[data-tab=strategy]');
 await p.click('[data-preset=fake]');
 await p.screenshot({path:'dist/Strategies.png',fullPage:true});
 await p.fill('#tlsPos','65');
 assert(await p.isDisabled('#applyStrategy'));
 await p.fill('#tlsPos','7');
 const source=await p.inputValue('#generated');
 assert.match(source,/multisplit --dpi-desync-split-pos=7,midsld/);
 for(const bad of [source+' extra',source.replace('pos=7','pos=65'),source+'\nOTHER="arbitrary"','']){
   await p.fill('#generated',bad);
   assert(await p.isDisabled('#saveProfile')&&await p.isDisabled('#applyStrategy'));
 }
 const pasted=source.replace('multisplit --dpi-desync-split-pos=7','multidisorder --dpi-desync-split-pos=8').replace('repeats=6','repeats=9');
 await p.fill('#generated',pasted);
 assert.equal(await p.inputValue('#tlsMethod'),'d');assert.equal(await p.inputValue('#quic'),'9');
 await p.click('#refresh');await p.waitForSelector('#refresh:enabled');
 assert.equal(await p.inputValue('#generated'),pasted);
 p.once('dialog',d=>d.accept('Local strategy'));
 await p.click('#saveProfile');
 await p.click('[data-preset=split]');
 await p.selectOption('#saved','Local strategy');
 assert.equal(await p.inputValue('#tlsPos'),'8');
 assert.equal(await p.inputValue('#generated'),pasted);
 await act('#applyStrategy');
 assert.equal(await p.textContent('#activeStrategy'),'Custom strategy');
 await act('#restore');
 assert.equal(await p.textContent('#activeStrategy'),'Original configuration');
 assert.equal(await p.locator('#flowChoice option').count(),23);
 await p.click('#flowPrev');
 assert.equal(await p.inputValue('#flowChoice'),'f22');
 await p.click('#flowNext');
 assert.equal(await p.inputValue('#generated'),'ZUI_ALT=f01');
 for(let i=1;i<=22;i++){
  const key='f'+String(i).padStart(2,'0');
  await p.selectOption('#flowChoice',key);
  assert.equal(await p.inputValue('#generated'),'ZUI_ALT='+key);
  assert.equal(await p.isDisabled('#applyStrategy'),false);
  assert.match(await p.textContent('#flowRules'),/--dpi-desync-fake-quic/);
 }
 await p.selectOption('#flowChoice','f09');
 assert.match(await p.textContent('#flowRules'),/YouTube/);
 await p.check('#flowDiscord');
 assert.match(await p.inputValue('#generated'),/ZUI_ALT=f09d\nTCP_PORTS=80,443,2053/);
 assert.match(await p.textContent('#flowRules'),/--dpi-desync-fake-discord/);
 await p.screenshot({path:'dist/Flowseal.png',fullPage:true});
 await p.setViewportSize({width:375,height:840});
 await p.selectOption('#flowChoice','f18');
 assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'ALT layout overflow');
 await p.setViewportSize({width:1100,height:940});
 await act('#applyStrategy');
 assert.equal(await p.textContent('#activeStrategy'),'FAKE TLS AUTO + Discord');
 await p.click('[data-preset=mixed]');
 assert(await p.isEnabled('#tlsPos'));
 await p.fill('#generated','ZUI_ALT=f23');assert(await p.isDisabled('#applyStrategy'));
 await p.fill('#generated','ZUI_ALT=f07');assert.equal(await p.inputValue('#flowChoice'),'f07');
 await p.click('#discard');assert.equal(await p.inputValue('#flowChoice'),'f18');
 await act('#restore');
 assert.equal(await p.inputValue('#flowChoice'),'');
 await p.click('[data-tab=home]');
 await p.selectOption('#mode','auto');await act('#apply');
 await p.click('#manage');
 await p.fill('#host','https://invalid.site');await p.click('#add');assert.match(await p.textContent('#notice'),/plain domain/);
 await p.fill('#host','test.net');await act('#add');await p.waitForSelector('[aria-label="Remove test.net"]');
 await p.click('.seg [data-list=exclude]');await p.fill('#host','test.net');await p.click('#add');assert.match(await p.textContent('#notice'),/other list/);
 await p.click('.seg [data-list=include]');await act('[aria-label="Remove test.net"]');
 await p.fill('#host','example.org\nfoo.example\nbar.example\nbad name\napple.com');
 assert.match(await p.textContent('#hostReport'),/2 new.*1 duplicate.*2 to review/);
 await p.click('#keepHosts');
 assert.equal(await p.inputValue('#host'),'foo.example\nbar.example');
 await p.click('.seg [data-list=exclude]');assert.equal(await p.inputValue('#host'),'test.net');
 await p.click('.seg [data-list=include]');assert.equal(await p.inputValue('#host'),'foo.example\nbar.example');
 await p.click('#add');await p.click('#confirm [value=cancel]');assert.equal(await p.inputValue('#host'),'foo.example\nbar.example');
 await p.click('#add');await p.click('#yes');await p.waitForSelector('[aria-label="Remove foo.example"]');
 assert.equal(await p.inputValue('#host'),'');
 await p.fill('#host',Array.from({length:257},(_,i)=>i+'.example').join('\n'));
 assert.match(await p.textContent('#hostReport'),/256/);await p.click('#clearHosts');
 await p.click('[data-tab=activity]');assert.match(await p.textContent('#details'),/auto/);
 await p.setViewportSize({width:375,height:800});
 for(const name of ['activity','domains','strategy','home']){
  await p.click('[data-tab='+name+']');assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'layout overflow on '+name);
 }
 assert.deepEqual(errors,[]);
 console.log('Preview: service, mode, lists, validation, history and mobile width OK');
 }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1})

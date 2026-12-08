import {chromium} from 'playwright-core';
import {spawn,spawnSync} from 'node:child_process';
import assert from 'node:assert/strict';

const chrome=process.env.CHROME_BIN||['google-chrome','chromium'].map(x=>spawnSync('which',[x],{encoding:'utf8'}).stdout.trim()).find(Boolean);
if(!chrome)throw Error('Chrome not installed');
const server=spawn('python3',['-m','http.server','5180','--bind','127.0.0.1','--directory','..'],{stdio:'ignore'});
try{
 let ok=false;for(let i=0;i<40;i++){try{ok=(await fetch('http://127.0.0.1:5180/index.html')).ok;if(ok)break}catch{}await new Promise(r=>setTimeout(r,300))}
 assert(ok,'Cannot load Noventra root index.html');
 const browser=await chromium.launch({executablePath:chrome,headless:true,args:['--no-sandbox']});
 try{
  const page=await browser.newPage({viewport:{width:1366,height:920}});
  const errs=[];page.on('pageerror',e=>errs.push(e.message));
  await page.addInitScript(()=>{
   const pages=['home','regulatory','gap','remediation','cet','ai','reports'];
   const permissions=pages.map(p=>'page:'+p);
   const dashboard={metrics:{regulatory_total:42,regulatory_pending:5,gap_total:7,gap_pending:3,actions_open:4,actions_closed:1,actions_overdue:2,cet_total:6,cet_reviewed:5,cet_ineffective:1,cet_score:80,pending_decisions:3,evidence_pending:1},
    trend:[{month:'Nov',findings:3,actions:2},{month:'Dec',findings:4,actions:2}],catalog:[],items:[],layouts:[],filters:{period_days:365,business_unit:''}};
   const workspace={regulatory:{documents:[{id:'doc1',title:'BCM - Test Document',clause_count:13,pending_review_count:3}],clauses:[{id:'c1',document_title:'BCM - Test Document',clause_number:'8.1',classification:'S'}]},
    gap:{findings:[{id:'f1',regulatory_clause_id:'c1',finding_summary:'Synthetic test gap',status:'pending'}],assessments:[],internal_documents:[],business_units:[]},
    remediation:{actions:[{action_id:'a1',action_title:'Synthetic recovery testing',status:'open',severity:'high',effective_due_date:'2026-12-28'}]},
    reminders:{queue:[],rules:[]},cet:{assessments:[],items:[]}};
   window.supabase={createClient(){return {
     auth:{getSession:async()=>({data:{session:{user:{id:'demo-test-user',email:'tester@example.test'}}}}),signOut:async()=>({error:null}),signInWithPassword:async()=>({data:{user:{email:'tester@example.test'}},error:null})},
     rpc:async(name,args)=>{
      let data=null;
      if(name==='get_my_access_v1')data={permissions,default_page:'home',role_label:'Head of Compliance'};
      else if(name==='get_phase9_dashboard_v1')data={...dashboard};
      else if(name==='save_phase9_dashboard_layout_v1')data={layout_id:'layout1'};
      else if(name==='get_phase3_7_workspace_v1')data=workspace;
      else if(name==='get_regulatory_library_v2')data=workspace.regulatory;
      else if(name==='get_gap_assessment_workspace_v2')data=workspace.gap;
      else if(name==='get_secure_upload_context_v1')data={regulatory_documents:[],remediation_actions:[]};
      else if(name==='get_phase10_intelligence_history_v1')data=[];
      else if(name==='get_phase8_builder_workspace_v1')data={};
      return {data,error:null};
     },
     storage:{from(){return {upload:async()=>({error:null})}}}
   }}};
  });
  await page.route('https://cdn.jsdelivr.net/**',r=>r.abort());
  await page.goto('http://127.0.0.1:5180/index.html',{waitUntil:'domcontentloaded'});
  try{await page.locator('.ne-embedded h1').waitFor({timeout:8000})}catch(e){
 console.error('INTEGRATION DEBUG',JSON.stringify({
  errors:errs,
  reactLoaded:await page.evaluate(()=>({bundle:typeof window.NoventraDashboard?.mount,status:window.__noventraReactBundleStatus,body:document.body.className,auth:document.getElementById('auth-root')?.innerText.slice(0,350),view:document.getElementById('view')?.innerText.slice(0,600),scripts:[...document.scripts].map(x=>x.src).filter(Boolean)})),
  html:(await page.locator('body').innerText()).slice(0,900)
 },null,2));
 throw e;
}
  assert.match(await page.locator('.ne-embedded h1').innerText(),/GRC Command Centre/);
  assert.equal(await page.locator('.ne-kpi').count(),4);
  assert.equal(await page.locator('.top').count(),1,'Legacy top bar remains');
  assert(await page.locator('.top').isVisible(),'Legacy header should be visible');
  assert(await page.locator('#dock').isVisible(),'Legacy navigation should remain visible');
  assert.equal(await page.locator('.ne-sidebar').count(),0,'No duplicate React sidebar');
  assert.equal(await page.getByRole('button',{name:/Card View/}).count(),1);
  await page.getByRole('button',{name:/Card View/}).click();
  assert.equal(await page.locator('.ne-module-card').count(),6);
  await page.getByRole('button',{name:/Intelligence View/}).click();
  assert.equal(await page.locator('.ne-linked-row').count(),1);
  await page.locator('.ne-module-card').count();
  await page.locator('#dock [data-go="regulatory"],#dock [data-page="regulatory"]').first().click();
  await page.waitForTimeout(250);
  assert.equal(await page.locator('.ne-embedded').count(),0,'React dashboard unmounted on legacy navigation');
  assert(await page.locator('.top').isVisible(),'Header should remain when switching to regulatory');
  await page.locator('#dock [data-go="home"],#dock [data-page="home"]').first().click();
  await page.locator('.ne-embedded h1').waitFor({timeout:5000});
  await page.locator('#signout').click();
  await page.waitForTimeout(250);
  assert.equal(await page.locator('.ne-embedded').count(),0);
  assert.equal(errs.length,0,JSON.stringify(errs));
  console.log('PASS: authenticated-shell mock / mount, 3 views, legacy navigation, header/dock, logout, no browser errors');
 }finally{await browser.close()}
}finally{server.kill('SIGTERM')}

import { chromium } from 'playwright-core';
import { spawn, spawnSync } from 'node:child_process';
import assert from 'node:assert/strict';

const browserPath=process.env.CHROME_BIN || ['google-chrome','chromium'].map(name=>spawnSync('which',[name],{encoding:'utf8'}).stdout.trim()).find(Boolean);
if(!browserPath)throw new Error('Chromium/Chrome executable missing');
const server=spawn(process.execPath,['node_modules/vite/bin/vite.js','--host','127.0.0.1','--port','5177','--strictPort'],{stdio:'ignore'});
const url='http://127.0.0.1:5177/preview.html';
try {
 let available=false;
 for(let i=0;i<40;i++){
  try {const r=await fetch(url);if(r.ok){available=true;break}} catch {}
  await new Promise(resolve=>setTimeout(resolve,300));
 }
 assert(available,'Vite preview server failed to start');
 const browser=await chromium.launch({executablePath:browserPath,args:['--no-sandbox'],headless:true});
 try {
  const page=await browser.newPage({viewport:{width:1440,height:950}});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.goto(url,{waitUntil:'networkidle'});
  await page.locator('.ne-kpi').first().waitFor();
  assert.equal(await page.locator('.ne-kpi').count(),4,'Four summary KPIs visible');
  assert.match(await page.locator('h1').innerText(),/GRC Command Centre/);
  assert.equal(await page.locator('.ne-score-panel').count(),1,'Control health gauge visible');
  assert.equal(await page.locator('.ne-milestone').count(),4,'Milestones from actual supplied demo records');
  await page.getByRole('button',{name:/Card View/}).click();
  assert.equal(await page.locator('.ne-module-card').count(),6,'Six authorised module cards');
  await page.getByRole('button',{name:/Intelligence View/}).click();
  assert.equal(await page.locator('.ne-linked-row').count(),3,'Only three source-linked relationships');
  await page.getByRole('button',{name:/Data View/}).click();
  await page.getByRole('button',{name:/Customize/}).click();
  await page.locator('.ne-customizer').waitFor();
  await page.getByRole('button',{name:'Save layout'}).click();
  await page.waitForTimeout(180);
  assert.equal(await page.locator('.ne-customizer').count(),0,'Save closes personalisation');
  await page.setViewportSize({width:390,height:844});
  await page.waitForTimeout(200);
  const overflow=await page.evaluate(()=>document.documentElement.scrollWidth-window.innerWidth);
  assert(overflow<=12,`Mobile horizontal overflow ${overflow}px`);
  assert.deepEqual(errors,[],'No browser JS exceptions');
  await page.close();
  process.stdout.write('PASS: Data/Card/Intelligence, metric cards, milestones, customisation save, 390px responsive, JS error-free\\n');
 } finally {await browser.close()}
} finally {
 server.kill('SIGTERM');
}

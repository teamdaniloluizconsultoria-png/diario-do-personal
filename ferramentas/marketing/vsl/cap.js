const {chromium}=require('playwright');const fs=require('fs'),path=require('path');const REPO='/home/user/diario-do-personal';
(async()=>{const b=await chromium.launch();const pos={};
async function nova(){const ctx=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:4,locale:'pt-BR',timezoneId:'America/Sao_Paulo'});const p=await ctx.newPage();p.on('pageerror',e=>console.log('ERRO',e.message));
await p.addInitScript(()=>localStorage.setItem('diario_personal_theme','light'));
await p.route('**/*',async r=>{const u=r.request().url();if(!u.startsWith('https://local.test/'))return r.fulfill({status:204,body:''});let q=new URL(u).pathname;if(q.endsWith('/'))q+='index.html';const f=path.join(REPO,q);if(!fs.existsSync(f))return r.fulfill({status:404,body:''});const t={'.html':'text/html; charset=utf-8','.svg':'image/svg+xml','.png':'image/png','.js':'text/javascript','.css':'text/css'}[path.extname(q)]||'application/octet-stream';return r.fulfill({contentType:t,body:fs.readFileSync(f)})});
await p.clock.install({time:new Date('2027-01-12T09:00:00-03:00')});await p.clock.resume();
await p.goto('https://local.test/demo/');await p.waitForSelector('#dm-folha');await p.click('[data-dm=livre]');
await p.addStyleTag({content:'#dm-bar,#toast,#dm-folha,#dm-troca{display:none!important}body.dm header{top:0!important}'});await p.waitForTimeout(500);return p}
async function foto(p,n,sel,tap){await p.waitForTimeout(350);const f=async s=>{const l=typeof s==='string'?p.locator(s).first():s.first();const r=await l.boundingBox();return r&&[r.x,r.y,r.width,r.height].map(Math.round)};
 pos[n]={foco:sel?await f(sel):null,toque:tap?await f(tap):null};await p.screenshot({path:'cap/'+n+'.jpg',type:'jpeg',quality:93});console.log(n,JSON.stringify(pos[n]))}
const ate=async(p,sel,y)=>{await p.locator(sel).first().evaluate((e,y)=>window.scrollTo(0,scrollY+e.getBoundingClientRect().top-y),y)};
await Promise.all([(async()=>{const p=await nova();
 await p.click('[data-dm=a]',{force:true}).catch(()=>{});await p.evaluate(()=>document.querySelector('[data-dm=a]').click());await p.waitForTimeout(1900);
 await foto(p,'alu_inicio');const fq='.card:has-text("Frequência")';await ate(p,fq,120);await foto(p,'alu_freq',fq);
 const mc='.card:has-text("Chave Pix")';await ate(p,mc,120);await foto(p,'alu_pix',mc,p.getByText('Copiar',{exact:false}));
 await p.evaluate(()=>{tab('aulas');window.scrollTo(0,0)});const c='.card:has(.b.j)';await p.waitForTimeout(300);await ate(p,c,130);await foto(p,'alu_falta',c,c+' .b.j');
 await p.locator(c+' .b.j').first().click();await foto(p,'alu_falta2',c);
 await p.evaluate(()=>{tab('rep');var r=S.rep.filter(r=>r.a==='a0'&&!r.data)[0];ui.sel=r.id;pickDayFull('2027-01-14')});await p.waitForTimeout(300);
 const s='.card:has(.slots)';await ate(p,s,120);await foto(p,'alu_slots',s,'.slots button:nth-child(2)');
 await p.locator('.slots button:nth-child(2)').first().click();await p.waitForTimeout(600);await p.evaluate(()=>{const m=document.getElementById('msgbox');if(m)closeMsg()});await foto(p,'alu_agendada');
 await p.evaluate(()=>document.querySelector('[data-dm=p]').click());await p.waitForTimeout(1900);
 await p.evaluate(()=>{ui.notifOpen=true;renderBell()});await foto(p,'per_aviso','#notif-pop');await p.evaluate(()=>{ui.notifOpen=false;renderBell();ui.date='2027-01-14';ui.repDow=4;tab('agenda')});
 await p.waitForTimeout(300);const r='.card:has(.tag.rep)';await ate(p,r,130);await foto(p,'per_repo',r)})(),
(async()=>{const p=await nova();await p.evaluate(()=>{tab('agenda');window.scrollTo(0,0)});const c='.card:has(.b.ok)';await foto(p,'per_pres',c,c+' .b.ok');await p.locator(c+' .b.ok').first().click();await foto(p,'per_pres2',c);
 await p.evaluate(()=>{ui.pendOpen=true;tab('rep');window.scrollTo(0,0)});await p.waitForTimeout(300);await p.evaluate(()=>{const e=[...document.querySelectorAll('#app .card')].find(c=>/Júlia/.test(c.textContent));if(e){e.id='julia';scrollTo(0,scrollY+e.getBoundingClientRect().top-140)}});await foto(p,'per_prazo','#julia');
 await p.evaluate(()=>{tab('pag');window.scrollTo(0,0)});await foto(p,'per_cobrar','.hoje-card','.hoje-row .b.wa');
 await p.evaluate(()=>openDrawer());await p.waitForTimeout(500);await p.evaluate(()=>{const e=[...document.querySelectorAll('#drawer .qm-list')][1];e.id='qml';document.querySelector('.drawer-panel').scrollTop=e.offsetTop-150});await foto(p,'per_msgs','#qml');
 await p.evaluate(()=>{closeDrawer();abrirMonteSemana()});await p.waitForTimeout(400);await foto(p,'per_mw1');console.log(await p.evaluate(()=>[...document.querySelectorAll('#app button')].map(b=>b.textContent.trim()).join('|')));
 const bt=p.locator('#app button.p').last();await bt.click();await p.waitForTimeout(400);await foto(p,'per_mw2');console.log(await p.evaluate(()=>document.querySelector('#app').innerText.slice(0,500)));
})()]);
fs.writeFileSync('cap/pos.json',JSON.stringify(pos));await b.close()})().catch(e=>{console.log('ERRO',e.message.slice(0,400));process.exit(1)});

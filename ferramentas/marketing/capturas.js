const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const REPO = path.resolve(__dirname, '../..'), OUT = path.resolve(process.argv[2] || (__dirname + '/../../../capturas')) + '/';
function dados(){
  const nomes=['Camila Duarte','Bruno Lima','Fernanda Rocha','Marcos Vieira','Júlia Martins','Pedro Alves','Renata Costa','Lucas Pereira','Ana Paula Souza','Rafael Nunes'];
  const alunos=[],aulas=[],contatos=[],codigos=[],pag=[],pres=[];
  const horas=['06:00:00','07:00:00','08:00:00','09:00:00','12:00:00','17:00:00','18:00:00','19:00:00','20:00:00','21:00:00'];
  nomes.forEach((n,i)=>{const id='a'+i;
    alunos.push({id,personal_id:'u1',nome:n,tipo:'presencial',valor:[450,380,520,400,450,600,350,480,420,500][i],venc:[7,7,10,5,7,15,1,20,7,10][i],pausa_inicio:null,pausa_fim:null,convite_em:'2026-12-01T10:00:00Z'});
    contatos.push({personal_id:'u1',aluno_id:id,telefone:'1191234'+String(5600+i)});
    codigos.push({personal_id:'u1',aluno_id:id,codigo:String(482100+i)});
    [1,3,5].forEach(d=>aulas.push({id:'c'+i+d,personal_id:'u1',aluno_id:id,dow:d,hora:horas[i]}));
    if([1,3,6,7,9].includes(i))pag.push({personal_id:'u1',aluno_id:id,mes:'2026-12'});
  });
  pres.push({personal_id:'u1',aluno_id:'a0',data:'2026-12-07',hora:'06:00:00',status:'p',is_reposicao:false});
  pres.push({personal_id:'u1',aluno_id:'a1',data:'2026-12-07',hora:'07:00:00',status:'p',is_reposicao:false});
  pres.push({personal_id:'u1',aluno_id:'a2',data:'2026-12-07',hora:'08:00:00',status:'p',is_reposicao:false});
  pres.push({personal_id:'u1',aluno_id:'a4',data:'2026-12-07',hora:'12:00:00',status:'j',is_reposicao:false});
  return {personais:[{user_id:'u1',nome_profissional:'Carol Mendes',whatsapp:'11999998888',pix_key:'carol@pix.com',piloto_ate:'2027-01-06',ativo:true,is_super_admin:false,plano:'piloto',assinatura_ate:null,assinatura_status:null}],
    vinculos:[{user_id:'s4',aluno_id:'a4',personal_id:'u1'},{user_id:'s0',aluno_id:'a0',personal_id:'u1'}],alunos,aulas,contatos,codigos_acesso:codigos,presencas:pres,
    reposicoes:[{id:'r1',personal_id:'u1',aluno_id:'a4',falta_data:'2026-12-07',falta_hora:'12:00:00',data:null,hora:null,origem:'falta',validade:null}],
    pagamentos:pag,creditos_motivos:[],
    app_config:[{personal_id:'u1',chave:'rep_slots_dow',valor:JSON.stringify({1:['10:00','11:00','15:00','16:00'],2:['07:00','10:00','15:00','16:00'],3:['10:00','11:00','15:00'],4:['09:00','10:00','15:00','16:00'],5:['10:00','15:00']})},{personal_id:'u1',chave:'aluno_feed',valor:'[]'}],
    metas_concluidas:[{user_id:'u1',meta:'app_instalado'},{user_id:'s4',meta:'app_instalado'},{user_id:'s4',meta:'video_avisar_falta'},{user_id:'s4',meta:'video_agendar_reposicao'}],push_inscricoes:[{user_id:'u1'},{user_id:'s4'}],lembAtivos:[]};
}
const EXTRA=`
      if(name === 'lembretes_alunos_ativos') return { data: [], error: null };
      if(name === 'agenda_ocupacao_personal' || name === 'admin_resumo_personais') return { data: [], error: null };
`;
const MOCK=fs.readFileSync(REPO+'/ferramentas/videos/mock.js','utf8').replace("      if(name === 'agenda_ocupacao_personal' || name === 'admin_resumo_personais') return { data: [], error: null };",EXTRA);
async function abrir(b,sess,theme){
  const ctx=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:2,locale:'pt-BR',timezoneId:'America/Sao_Paulo'});
  const page=await ctx.newPage(); const D=dados();
  page.on('pageerror',e=>console.log('ERRO',e.message));
  await page.route('**/*',async r=>{const u=r.request().url();
    if(u.includes('supabase-js'))return r.fulfill({contentType:'application/javascript',body:'window.__DADOS='+JSON.stringify(D)+';\nwindow.__SESS='+sess+';\n'+MOCK});
    if(u.startsWith('https://local.test/')){let p=new URL(u).pathname;if(p.endsWith('/'))p+='index.html';const f=path.join(REPO,p);if(!fs.existsSync(f))return r.fulfill({status:404,body:''});
      let body=fs.readFileSync(f);if(p==='/login/index.html')body=body.toString().replace(/ integrity="[^"]*"/g,'');
      return r.fulfill({contentType:p.endsWith('.html')?'text/html':p.endsWith('.svg')?'image/svg+xml':p.endsWith('.png')?'image/png':'application/octet-stream',body});}
    return r.abort();});
  await page.addInitScript(t=>{try{localStorage.setItem('diario_personal_theme',t);['u1','s4'].forEach(u=>{localStorage.setItem('diario_metas_ok_'+u,'1');localStorage.setItem('diario_lemb_convite_'+u,String(Date.now()+9e9))})}catch(e){}},theme);
  await page.clock.setFixedTime(new Date('2026-12-07T09:10:00-03:00'));
  await page.goto('https://local.test/login/');
  await page.waitForSelector('.tab-btn'); await page.waitForFunction(()=>!document.getElementById('splash'),null,{timeout:15000}).catch(()=>{});
  await page.waitForTimeout(600);
  return page;
}
async function limpar(page){await page.evaluate(()=>{document.querySelectorAll('.card.metas,#toast,.alert-teste').forEach(e=>e.remove());window.scrollTo(0,0)});await page.waitForTimeout(150)}

const POS={};
async function alvo(page,sel,txt,frac){ // rola o elemento para a posição frac da tela e devolve o centro
  const loc=page.locator(sel,{hasText:txt}).first();
  await loc.evaluate((e,f)=>{const r=e.getBoundingClientRect();window.scrollBy(0,r.top+r.height/2-window.innerHeight*f)},frac==null?.5:frac);
  await page.waitForTimeout(250);const bx=await loc.boundingBox();return {x:Math.round(bx.x+bx.width/2),y:Math.round(bx.y+bx.height/2)};
}
async function snap(page,n,tapPos){await page.evaluate(()=>document.querySelectorAll('.card.metas,#toast,.alert-teste').forEach(e=>e.remove()));await page.waitForTimeout(150);await page.screenshot({path:OUT+n+'.png'});POS[n]=tapPos||null;console.log('ok',n,JSON.stringify(tapPos||''))}
async function botoes(page){return page.evaluate(()=>Array.from(document.querySelectorAll('button')).filter(b=>b.offsetParent).map(b=>b.textContent.trim().slice(0,30)).join(' | '))}
(async()=>{
  const b=await chromium.launch();
  // PERSONAL: agenda
  let p=await abrir(b,"{user:{id:'u1',email:'carol@exemplo.com'},access_token:'x'}",'light');
  await p.evaluate(()=>tab('agenda'));await p.waitForTimeout(300);
  let t=await alvo(p,'.card:has-text("09:00") button','Presente',.45);
  await snap(p,'ag1',t);
  await p.mouse.click(t.x,t.y);await p.waitForTimeout(400);await snap(p,'ag2');
  // PERSONAL: pagamentos
  await p.evaluate(()=>{tab('pag');window.scrollTo(0,0)});await p.waitForTimeout(300);
  t=await alvo(p,'button','Cobrar',.3);await p.evaluate(()=>window.scrollTo(0,0));await p.waitForTimeout(200);
  const bx=await p.locator('button',{hasText:'Cobrar'}).first().boundingBox();await snap(p,'pg1',{x:Math.round(bx.x+bx.width/2),y:Math.round(bx.y+bx.height/2)});
  // ALUNO (Camila): avisar falta -> crédito -> agendar
  let a=await abrir(b,"{user:{id:'s0',email:'camila@exemplo.com'},access_token:'x'}",'light');
  await a.evaluate(()=>tab('inicio'));await a.waitForTimeout(300);await snap(a,'al-inicio');
  await a.evaluate(()=>tab('aulas'));await a.waitForTimeout(300);
  t=await alvo(a,'button','Avisar que vou faltar',.55);await snap(a,'r1',t);
  await a.mouse.click(t.x,t.y);await a.waitForTimeout(500);
  console.log('apos clicar:',await botoes(a));
  const ok=a.locator('#msgbox button',{hasText:/Sim|OK|Confirmar|Avisar/}).first();
  if(await ok.count()&&await ok.isVisible()){const ob=await ok.boundingBox();await snap(a,'r1b',{x:Math.round(ob.x+ob.width/2),y:Math.round(ob.y+ob.height/2)});await ok.click();await a.waitForTimeout(500);}
  await snap(a,'r2');
  await a.evaluate(()=>{tab('rep');window.scrollTo(0,0)});await a.waitForTimeout(400);
  t=await alvo(a,'button','Selecionada',.4);await snap(a,'r3');
  t=await alvo(a,'button','Ter, 08/12',.5);await snap(a,'r4',t);
  await a.mouse.click(t.x,t.y);await a.waitForTimeout(500);
  t=await alvo(a,'button','10:00',.5);await snap(a,'r5',t);
  await a.mouse.click(t.x,t.y);await a.waitForTimeout(500);
  console.log('apos horario:',await botoes(a));
  const ok2=a.locator('#msgbox button').last();
  if(await ok2.count()&&await ok2.isVisible()){const ob=await ok2.boundingBox();await snap(a,'r6',{x:Math.round(ob.x+ob.width/2),y:Math.round(ob.y+ob.height/2)});await ok2.click();await a.waitForTimeout(600);}
  t=await alvo(a,'button','Desmarcar',.3);await snap(a,'r7');
  fs.writeFileSync(OUT+'pos.json',JSON.stringify(POS,null,1));
  await a.screenshot({path:OUT+'rep-explorar.png',fullPage:true});
  await b.close();
})();

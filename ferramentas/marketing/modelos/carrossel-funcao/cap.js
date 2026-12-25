const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const REPO = path.resolve(__dirname, '../../../..'), OUT = path.resolve(process.argv[2] || (__dirname + '/../../../capturas')) + '/';
function dados(){
  const nomes=['Camila Duarte','Bruno Lima','Fernanda Rocha','Marcos Vieira','Júlia Martins','Pedro Alves','Renata Costa','Lucas Pereira','Ana Paula Souza','Rafael Nunes'];
  const alunos=[],aulas=[],contatos=[],codigos=[],pag=[],pres=[];
  const horas=['06:00:00','07:00:00','08:00:00','09:00:00','12:00:00','17:00:00','18:00:00','19:00:00','20:00:00','21:00:00'];
  nomes.forEach((n,i)=>{const id='a'+i;
    alunos.push({id,personal_id:'u1',nome:n,tipo:'presencial',valor:[450,380,520,400,450,600,350,480,420,500][i],venc:[7,7,10,5,7,15,1,20,7,10][i],pausa_inicio:null,pausa_fim:null,convite_em:'2026-12-01T10:00:00Z'});
    contatos.push({personal_id:'u1',aluno_id:id,telefone:'1191234'+String(5600+i)});
    codigos.push({personal_id:'u1',aluno_id:id,codigo:String(482100+i)});
    (i%2?[1,3,5]:[2,4]).forEach(d=>aulas.push({id:'c'+i+d,personal_id:'u1',aluno_id:id,dow:d,hora:horas[i]}));
    if([1,3,6,7,9].includes(i))pag.push({personal_id:'u1',aluno_id:id,mes:'2026-12'});
  });
  pres.push({personal_id:'u1',aluno_id:'a0',data:'2026-12-07',hora:'06:00:00',status:'p',is_reposicao:false});
  pres.push({personal_id:'u1',aluno_id:'a1',data:'2026-12-07',hora:'07:00:00',status:'p',is_reposicao:false});
  pres.push({personal_id:'u1',aluno_id:'a2',data:'2026-12-07',hora:'08:00:00',status:'p',is_reposicao:false});
  pres.push({personal_id:'u1',aluno_id:'a4',data:'2026-12-07',hora:'12:00:00',status:'j',is_reposicao:false});
  return {dias_fechados:[],personais:[{user_id:'u1',nome_profissional:'Carol Mendes',whatsapp:'11999998888',pix_key:'carol@pix.com',piloto_ate:'2027-01-06',ativo:true,is_super_admin:false,plano:'piloto',assinatura_ate:null,assinatura_status:null}],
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
async function abrir(b,sess,theme,mud){
  const ctx=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:3,locale:'pt-BR',timezoneId:'America/Sao_Paulo'});
  const page=await ctx.newPage(); const D=dados();if(mud)mud(D);
  page.on('pageerror',e=>console.log('ERRO',e.message));
  await page.route('**/*',async r=>{const u=r.request().url();
    if(u.includes('supabase-js'))return r.fulfill({contentType:'application/javascript',body:'window.__DADOS='+JSON.stringify(D)+';\nwindow.__SESS='+sess+';\n'+MOCK});
    if(u.startsWith('https://local.test/')){let p=new URL(u).pathname;if(p.endsWith('/'))p+='index.html';const f=path.join(REPO,p);if(!fs.existsSync(f))return r.fulfill({status:404,body:''});
      let body=fs.readFileSync(f);if(p==='/login/index.html')body=body.toString().replace(/ integrity="[^"]*"/g,'');
      return r.fulfill({contentType:p.endsWith('.html')?'text/html':p.endsWith('.svg')?'image/svg+xml':p.endsWith('.png')?'image/png':'application/octet-stream',body});}
    return r.abort();});
  await page.addInitScript(t=>{try{localStorage.setItem('diario_personal_theme',t);['u1','s4'].forEach(u=>{localStorage.setItem('diario_metas_ok_'+u,'1');localStorage.setItem('diario_lemb_convite_'+u,String(Date.now()+9e9))})}catch(e){}},theme);
  await page.clock.setFixedTime(new Date('2026-12-26T08:10:00-03:00'));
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
  const b=await chromium.launch({args:['--lang=pt-BR'],env:{...process.env,LANG:'pt_BR.UTF-8',LANGUAGE:'pt_BR'}});
  const el=async(p,sel,n)=>{await p.locator(sel).first().screenshot({path:OUT+n+'.png'});console.log('el',n,JSON.stringify(await p.locator(sel).first().boundingBox()))};
  let p=await abrir(b,"{user:{id:'u1',email:'carol@exemplo.com'},access_token:'x'}",'light');
  await p.evaluate(()=>{tab('agenda');abrirFechar()});await p.waitForTimeout(500);await limpar(p);
  await p.fill('#fe-ini','2026-12-31');await p.evaluate(()=>feData());await p.fill('#fe-fim','2027-01-01');await p.evaluate(()=>feData());await p.waitForTimeout(200);
  await p.fill('#fe-motivo','Ano Novo');await p.waitForTimeout(200);
  await p.locator('#fecha-card').evaluate(e=>window.scrollBy(0,e.getBoundingClientRect().top-90));await snap(p,'f1');
  await p.locator('#fecha-card button',{hasText:/^Vou repor/}).click();await p.waitForTimeout(300);
  console.log('motivo',await p.inputValue('#fe-motivo'));
  await p.locator('#fecha-card').evaluate(e=>window.scrollBy(0,e.getBoundingClientRect().top-90));await snap(p,'f2');
  console.log('RC',JSON.stringify(await p.evaluate(()=>Array.from(document.querySelectorAll('#fecha-card, #fecha-card .f, #fecha-card label, #fe-prev, .fecha-chips, #fe-dias, #fecha-card .btns')).map(e=>{const r=e.getBoundingClientRect();return [e.id||e.className,r.x,r.y,r.width,r.height].map(v=>typeof v=='number'?Math.round(v):v)}))));
  await p.locator('#fecha-card button.b.p',{hasText:'Fechar agenda'}).click();await p.waitForTimeout(400);await p.screenshot({path:OUT+'f3.png'});
  console.log(await p.evaluate(()=>document.querySelector('#msgbox,#msg')?.innerText));
  await p.locator('button:visible',{hasText:/^(OK|Confirmar|Sim)$/}).first().click();await p.waitForTimeout(700);await p.screenshot({path:OUT+'f4.png'});
  console.log(await p.evaluate(()=>document.body.innerText.slice(0,500)));
  const D=await p.evaluate(()=>JSON.stringify(window.__DADOS||null));require('fs').writeFileSync(OUT+'D.json',D||'');
  const ok=p.locator('button:visible',{hasText:/^(OK|Entendi|Fechar)$/}).first();if(await ok.count())await ok.click().catch(()=>{});
  await p.evaluate(()=>{const e=document.getElementById('fecha-card');if(e){ui.fe=null;snap()}window.scrollTo(0,0)});await p.waitForTimeout(400);await p.screenshot({path:OUT+'f5.png'});
  // onde fica o botão
  let q=await abrir(b,"{user:{id:'u1',email:'carol@exemplo.com'},access_token:'x'}",'light');
  await q.evaluate(()=>{tab('agenda');});
  await limpar(q);console.log(await botoes(q));
  const mud=D=>{D.dias_fechados=[{personal_id:'u1',data:'2026-12-31',motivo:'Ano Novo',repoe:true},{personal_id:'u1',data:'2027-01-01',motivo:'Ano Novo',repoe:true}];
    D.pagamentos.push({personal_id:'u1',aluno_id:'a4',mes:'2026-12'});D.reposicoes=[{id:'x1',personal_id:'u1',aluno_id:'a4',falta_data:null,falta_hora:null,data:null,hora:null,origem:'manual',validade:'2027-01-31',fechado_data:'2026-12-31'}];};
  let a=await abrir(b,"{user:{id:'s4',email:'julia@exemplo.com'},access_token:'x'}",'light',mud);
  await a.evaluate(()=>tab('inicio'));await a.waitForTimeout(400);await limpar(a);await a.screenshot({path:OUT+'a1.png'});
  await a.evaluate(()=>{tab('rep');window.scrollTo(0,0)});await a.waitForTimeout(400);await limpar(a);await a.screenshot({path:OUT+'a2.png'});
  await a.locator('button:visible',{hasText:'Seg, 04/01'}).first().click();await a.waitForTimeout(500);await limpar(a);
  const rc=async(p,o)=>{for(const k in o)console.log('RC',k,JSON.stringify(await p.locator(o[k]).first().boundingBox()))};
  await a.addStyleTag({content:'nav,.dock,.tabs,.tabbar,#fab,.fab,.wa-fab,[class*=fab],[class*=float]{visibility:hidden!important}'});await a.evaluate(()=>{document.querySelectorAll('body *').forEach(e=>{if(getComputedStyle(e).position==='fixed')e.style.visibility='hidden'})});await a.locator('.card',{hasText:'Horários livres'}).first().screenshot({path:OUT+'a3.png'});
  await a.evaluate(()=>{tab('inicio');window.scrollTo(0,0)});await a.waitForTimeout(300);await a.locator('.card',{hasText:'Sem aula'}).last().screenshot({path:OUT+'a4.png'});
  await b.close();
})();

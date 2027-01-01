const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
// Base das capturas: const {lanca,abrir,limpar,some,sess}=require('.../base.js'). Ver LEIA-ME (carrossel de função).
const REPO = path.resolve(__dirname, '../../../..');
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
// op: mud(D) muda os dados; agora = data e hora da tela; espera = seletor que indica a tela pronta
async function abrir(b,sess,op){
  op=op||{};const theme=op.tema||'light',mud=op.mud;
  const ctx=await b.newContext({viewport:{width:op.w||390,height:op.h||844},deviceScaleFactor:op.esc||3,locale:'pt-BR',timezoneId:'America/Sao_Paulo'});
  const page=await ctx.newPage(); const D=dados();if(mud)mud(D);
  page.on('pageerror',e=>console.log('ERRO',e.message));
  await page.route('**/*',async r=>{const u=r.request().url();
    if(u.includes('supabase-js'))return r.fulfill({contentType:'application/javascript',body:'window.__DADOS='+JSON.stringify(D)+';\nwindow.__SESS='+sess+';\n'+MOCK});
    if(u.startsWith('https://local.test/')){let p=new URL(u).pathname;if(p.endsWith('/'))p+='index.html';const f=path.join(REPO,p);if(!fs.existsSync(f))return r.fulfill({status:404,body:''});
      let body=fs.readFileSync(f);if(p==='/login/index.html')body=body.toString().replace(/ integrity="[^"]*"/g,'');
      return r.fulfill({contentType:p.endsWith('.html')?'text/html':p.endsWith('.svg')?'image/svg+xml':p.endsWith('.png')?'image/png':'application/octet-stream',body});}
    return r.abort();});
  await page.addInitScript(t=>{try{localStorage.setItem('diario_personal_theme',t);['u1','s0','s1','s2','s3','s4','s5','s6','s7','s8','s9'].forEach(u=>{localStorage.setItem('diario_metas_ok_'+u,'1');localStorage.setItem('diario_lemb_convite_'+u,String(Date.now()+9e9))})}catch(e){}},theme);
  await page.clock.setFixedTime(new Date(op.agora||Date.now()));
  await page.goto('https://local.test/login/');
  await page.waitForSelector(op.espera||'.tab-btn'); await page.waitForFunction(()=>!document.getElementById('splash'),null,{timeout:15000}).catch(()=>{});
  await page.waitForTimeout(600);
  return page;
}
async function limpar(page){await page.evaluate(()=>{document.querySelectorAll('.card.metas,#toast,.alert-teste').forEach(e=>e.remove());window.scrollTo(0,0)});await page.waitForTimeout(150)}

// esconde o que fica flutuando (menu de baixo, botões), para recortar um cartão limpo
async function some(page){await page.evaluate(()=>document.querySelectorAll('body *').forEach(e=>{if(getComputedStyle(e).position==='fixed')e.style.visibility='hidden'}))}
const sess=(id,mail)=>"{user:{id:'"+id+"',email:'"+mail+"'},access_token:'x'}";
const lanca=()=>chromium.launch({args:['--lang=pt-BR'],env:{...process.env,LANG:'pt_BR.UTF-8',LANGUAGE:'pt_BR'}});
module.exports={lanca,abrir,limpar,some,sess,dados,REPO};

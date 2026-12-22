/* Tour da demonstração. Roda depois do app (/login/index.html) e usa as funções dele (tab, snap, S, ui...).
   Caminho: agenda do Personal → cobrança → celular da aluna (avisa a falta e remarca) → de volta, tudo na agenda. */
(function(){
  var CADASTRO='/login/?cadastro=personal',CAMILA='a0';
  var papel='p',passo=-1,relogio=null,toques=0,convidou=false,aoFecharLink=null,ocupado=false;
  function el(id){return document.getElementById(id)}
  function novo(id,html,pai){var e=el(id);if(e)e.remove();e=document.createElement('div');e.id=id;e.innerHTML=html;(pai||document.body).appendChild(e);return e}
  function some(id){var e=el(id);if(e)e.remove()}

  /* ---------- contagem anônima (mesma regra de contarFunil em /index.html e /login/index.html) ---------- */
  function contar(etapa){
    try{
      if(navigator.webdriver||/bot|crawl|spider|facebookexternalhit/i.test(navigator.userAgent||''))return;
      var L=window.localStorage,Z=window.sessionStorage;
      for(var i=0;i<L.length;i++)if(/^diario_papel_/.test(L.key(i)||''))return;
      var q=new URLSearchParams(location.search),o=Z.getItem('diario_origem')||'';
      if(q.get('o')==='ads'||/paid|cpc|ads/i.test(q.get('utm_medium')||''))o='ads';
      else if(q.get('o')==='wa')o='wa';
      else if(!o)o=q.get('fbclid')||/Instagram|FBAN|FBAV/.test(navigator.userAgent||'')?'meta':'direto';
      Z.setItem('diario_origem',o);
      var d=new Date(),dia=d.getFullYear()+'-'+(d.getMonth()+1)+'-'+d.getDate(),g=null;
      try{g=JSON.parse(L.getItem('diario_funil')||'null')}catch(e){}
      if(!g||g.d!==dia||!g.e)g={d:dia,e:{}};
      if(g.e[etapa])return;
      g.e[etapa]=1;L.setItem('diario_funil',JSON.stringify(g));
      fetch(SUPABASE_URL+'/rest/v1/rpc/contar_funil',{method:'POST',keepalive:true,headers:{'apikey':SUPABASE_KEY,'Content-Type':'application/json'},body:JSON.stringify({p_etapa:etapa,p_origem:o})}).catch(function(){});
    }catch(e){}
  }
  try{window.sessionStorage.setItem('diario_demo','1')}catch(e){}

  /* ---------- o que não faz sentido na demonstração ---------- */
  contarFunil=function(){};
  pushSuportado=function(){return false};
  checkPushState=function(){};
  registrarUso=function(){};
  abrirCheckout=function(){convite()};
  signOutApp=function(){location.href='/'};
  openChangePassModal=function(){showMsg('Aqui é só a demonstração. Na sua conta, você troca a senha por este botão.')};
  ativarPush=testarPush=desativarPush=function(){showMsg('Aqui é só a demonstração. Na sua conta, este botão liga os avisos no celular.')};

  /* ---------- barra do topo ---------- */
  document.body.classList.add('dm');
  var bar=document.createElement('div');bar.id='dm-bar';
  bar.innerHTML='<div class="in"><button type="button" class="tr" data-dm="tour">Tour</button>'+
    '<div class="sg" role="group" aria-label="De quem é o celular"><button type="button" data-dm="p">Personal</button><button type="button" data-dm="a">Aluno</button></div>'+
    '<a class="cta" href="'+CADASTRO+'" data-dm="conta">Criar conta</a></div>';
  document.body.insertBefore(bar,document.body.firstChild);
  function pintaBar(){bar.querySelectorAll('.sg button').forEach(function(b){var on=b.getAttribute('data-dm')===papel;b.className=on?'on':'';b.setAttribute('aria-pressed',on)})}
  pintaBar();

  /* ---------- troca de celular ---------- */
  function trocar(p,feito){
    if(p===papel){if(feito)feito();return}
    if(ocupado)return;
    ocupado=true;papel=p;pintaBar();
    var t=novo('dm-troca','<div class="fone"></div><b>'+(p==='a'?'Agora, o celular da Camila':'De volta ao seu celular')+'</b><span>'+(p==='a'?'Ela é uma das alunas da Carol':'Veja o que mudou na agenda')+'</span>');
    closeMsg();if(ui.drawer)closeDrawer();
    ui.notifOpen=false;ui.sel=null;ui.scope=null;ui.day='';ui.mon=null;ui.maxDate=null;ui.maxMonth=null;ui.alunoSel=null;ui.mw=null;ui.aulasMes='cur';
    ui.date=hoje();ui.repDow=null;ui.tab=p==='a'?'inicio':'agenda';
    window.__demoSessao(p);
    var ini=Date.now();
    var v=setInterval(function(){
      var pronto=OWNER===(p==='p')&&UID===(p==='p'?'u1':'s0')&&!isRefreshing;
      if((pronto&&Date.now()-ini>1150)||Date.now()-ini>5000){
        clearInterval(v);ocupado=false;window.scrollTo(0,0);if(feito)feito();
        t.className='sai';setTimeout(function(){if(t.parentNode)t.remove()},260);
      }
    },80);
  }

  /* ---------- WhatsApp vira prévia ---------- */
  window.__demoLink=function(url){
    var m=url.match(/^https:\/\/wa\.me\/[^?]*\?text=(.*)$/);
    if(!m){if(/pay\.kiwify/.test(url))convite();return}
    var txt='';try{txt=decodeURIComponent(m[1])}catch(e){}
    folha('<h2>A mensagem já sai pronta</h2><p>No app de verdade, este botão abre o WhatsApp com o texto escrito. É só enviar:</p><div class="wa"><div>'+esc(txt)+'</div></div><button type="button" class="dm-b g" data-dm="fechar">'+(passo>=0?'Continuar o tour →':'Entendi')+'</button>');
  };

  /* ---------- folhas ---------- */
  function folha(h){return novo('dm-folha','<div class="cx" role="dialog" aria-modal="true">'+h+'</div>')}
  function inicio(){
    folha('<h2>Conheça o app</h2><p>Este é o app de verdade, com alunos inventados. Pode tocar em tudo: nada do que você fizer aqui é salvo.</p><p>Você é a <b style="color:var(--ink)">Carol</b>, Personal com a agenda cheia.</p>'+
      '<button type="button" class="dm-b g" data-dm="comecar">Fazer o tour de 1 minuto →</button><button type="button" class="dm-b g s" data-dm="livre">Prefiro ver sozinho</button>');
  }
  function fim(){
    contar('tour');
    folha('<h2>Agora imagine com os seus alunos</h2><ul><li>O aluno avisa a falta e remarca sozinho</li><li>A agenda se atualiza sem conversa no WhatsApp</li><li>A cobrança do dia já sai escrita</li></ul>'+
      '<a class="dm-b g" href="'+CADASTRO+'" data-dm="conta">Criar minha conta grátis</a><button type="button" class="dm-b g s" data-dm="livre">Continuar vendo o app</button><p class="nt">30 dias grátis, sem cartão. Depois, R$ 19,90 por mês, se você quiser continuar.</p>');
  }
  function convite(){
    convidou=true;
    folha('<h2>Gostou? Monte a sua agenda</h2><p>Leva poucos minutos: nome, e-mail e senha, e você já cadastra os seus alunos.</p>'+
      '<a class="dm-b g" href="'+CADASTRO+'" data-dm="conta">Criar minha conta grátis</a><button type="button" class="dm-b g s" data-dm="fechar">Continuar vendo o app</button><p class="nt">30 dias grátis, sem cartão. Depois, R$ 19,90 por mês, se você quiser continuar.</p>');
  }

  /* ---------- passos ---------- */
  var base={};
  function q(s){return document.querySelector(s)}
  function camila(f){return S.rep.filter(function(r){return r.a===CAMILA&&f(r)})[0]}
  var P=[
    {quem:'Agenda da Carol',txt:'Estes são os alunos de hoje. O primeiro chegou: toque em <b>Presente</b>.',
      entra:function(){ui.date=hoje();ui.repDow=null;tab('agenda');base.n=Object.keys(S.reg).length},
      alvo:function(){return q('#app .btns .b.ok:not(.on)')||q('#app .btns .b.ok')},area:function(e){return e.closest('.card')},toca:function(){return q('#app .btns .b.ok:not(.on)')},
      feito:function(){return Object.keys(S.reg).length>base.n}},
    {quem:'Pagamentos',txt:'Quem vence hoje aparece aqui, sem planilha. Toque em <b>Cobrar</b> e veja a mensagem.',
      entra:function(){tab('pag');base.link=false},
      alvo:function(){return q('#app .hoje-row .b.wa')||Array.prototype.filter.call(document.querySelectorAll('#app .b'),function(b){return /^Cobrar/.test(b.textContent.trim())})[0]},area:function(e){return e.closest('.card')},
      feito:function(){return base.link}},
    {quem:'Celular da Camila, sua aluna',papel:'a',txt:'A Camila não vai poder treinar. Ela mesma toca em <b>Avisar que vou faltar</b>.',
      entra:function(){tab('aulas');base.j=S.rep.filter(function(r){return r.a===CAMILA&&!r.data}).length},
      alvo:function(){return q('#app .card .btns .b.j:not(.on)')},area:function(e){return e.closest('.card')},
      feito:function(){return S.rep.filter(function(r){return r.a===CAMILA&&!r.data}).length>base.j}},
    {quem:'Celular da Camila, sua aluna',papel:'a',txt:'A falta virou uma aula para repor. Ela escolhe <b>sozinha</b> um horário que você liberou. Toque em um.',
      entra:function(){
        var a=myAluno(),r=camila(function(x){return !x.data});tab('rep');if(!r)return;
        ui.sel=r.id;var d=pd(hoje()),lim=repPrazo(r);
        if(r.orig&&r.orig>=iso(d)){d=pd(r.orig);d.setDate(d.getDate()+1)} /* outro dia: remarcar para a mesma aula não faria sentido */
        for(var i=0;i<16;i++){var ds=iso(d);if(ds>lim)break;if(slotsFor(ds,12).length){pickDayFull(ds);break}d.setDate(d.getDate()+1)}
      },
      alvo:function(){return q('#app .slots button:not(:disabled)')},area:function(e){return e.closest('.card')},
      qualquer:true,feito:function(){return !!camila(function(r){return r.data&&r.data>=hoje()})}},
    {quem:'Celular da Carol',papel:'p',txt:'Você soube na hora, <b>sem trocar uma mensagem</b>: a Camila avisou a falta e já remarcou.',
      entra:function(){tab('agenda');ui.notifOpen=true;renderBell()},
      alvo:function(){return q('#notif-pop:not([hidden])')},area:function(e){return e},info:true,sai:function(){ui.notifOpen=false;renderBell()}},
    {quem:'Celular da Carol',papel:'p',txt:'E a reposição <b>já está na sua agenda</b>. Nada para guardar de cabeça.',
      entra:function(){var r=camila(function(x){return x.data&&x.data>=hoje()});tab('agenda');if(r){ui.date=r.data;ui.repDow=pd(r.data).getDay();render()}},
      alvo:function(){return Array.prototype.filter.call(document.querySelectorAll('#app .card'),function(c){return c.querySelector('.hora')&&c.querySelector('.tag.rep')&&/Camila/.test(c.textContent)})[0]||q('#app .card')},area:function(e){return e},info:true}
  ];
  function ir(i){
    var ant=P[passo];if(ant&&ant.sai)ant.sai();
    clearInterval(relogio);some('dm-foco');some('dm-card');
    if(i>=P.length){passo=-1;document.body.classList.remove('dm-on');fim();return}
    passo=i;var s=P[i];document.body.classList.add('dm-on');
    trocar(s.papel||'p',function(){
      if(passo!==i)return;
      s.entra();
      setTimeout(function(){if(passo===i)mostrar(s,i)},120);
    });
  }
  function rolar(e){var r=e.getBoundingClientRect();window.scrollTo(0,Math.max(0,window.scrollY+r.top-Math.min(150,innerHeight*.2)))}
  function mostrar(s,i){
    var e=s.alvo();if(!e){ir(i+1);return}
    if(getComputedStyle(s.area(e)).position!=='fixed')rolar(s.area(e));
    var f=novo('dm-foco','');
    var c=novo('dm-card','<span class="q">'+s.quem+'</span><p>'+s.txt+'</p><div class="pe"><span class="pt" aria-label="Passo '+(i+1)+' de '+P.length+'">'+P.map(function(_,k){return '<i class="'+(k===i?'on':'')+'"></i>'}).join('')+'</span>'+
      '<span><button type="button" class="dm-b l" data-dm="sair">Sair</button><button type="button" class="dm-b" data-dm="prox">'+(i===P.length-1?'Concluir':'Próximo')+'</button></span></div>');
    c.setAttribute('role','status');c.className='baixo';
    var fim=false,lado='';
    function segue(){
      var a=s.alvo();if(!a)return;
      var r=s.area(a).getBoundingClientRect(),g=6;
      f.style.top=(r.top-g)+'px';f.style.left=Math.max(4,r.left-g)+'px';f.style.width=Math.min(innerWidth-8,r.width+g*2)+'px';f.style.height=(r.height+g*2)+'px';
      /* o cartão fica do lado em que não cobre o alvo */
      var h=c.offsetHeight,sobe=r.bottom>innerHeight-h-20&&r.top-64>h*.6;
      var l=sobe?'cima':'baixo';if(l!==lado){lado=l;c.className=l}
    }
    segue();
    relogio=setInterval(function(){
      if(!fim&&!s.info&&!el('dm-folha')&&s.feito()){fim=true;clearInterval(relogio);setTimeout(function(){if(passo===i)ir(i+1)},s.papel==='a'||i===0?650:150);return}
      segue();
    },60);
  }
  function sairTour(){
    var s=P[passo];passo=-1;if(s&&s.sai)s.sai();
    clearInterval(relogio);some('dm-foco');some('dm-card');some('dm-folha');document.body.classList.remove('dm-on');
  }

  /* ---------- toques ---------- */
  function acao(d,ev){
    if(d==='conta'){contar('conta_demo');lead();return}  /* segue o link */
    ev.preventDefault();ev.stopPropagation();
    if(ocupado)return;
    if(d==='comecar'){some('dm-folha');ir(0)}
    else if(d==='tour'){sairTour();ir(0)}
    else if(d==='livre'){some('dm-folha');toast('Toque em tudo: nada é salvo')}
    else if(d==='fechar'){some('dm-folha');if(passo>=0)base.link=true}
    else if(d==='sair')sairTour();
    else if(d==='prox'){
      var s=P[passo];if(!s)return;
      if(s.info)ir(passo+1);
      else{var b=(s.toca||s.alvo)();if(b)b.click();else ir(passo+1)}
    }
    else if(d==='p'||d==='a'){if(passo>=0)sairTour();some('dm-folha');trocar(d)}
  }
  /* Clique do botão de criar conta: o mesmo evento Lead do site, sem carregar o Pixel aqui */
  function lead(){
    try{
      if(navigator.webdriver)return;
      var fbp=(document.cookie.match(/(?:^|; )_fbp=([^;]+)/)||[])[1],fbc=(document.cookie.match(/(?:^|; )_fbc=([^;]+)/)||[])[1];
      new Image().src='https://www.facebook.com/tr?id=2326555251465144&ev=Lead&noscript=1&dl='+encodeURIComponent(location.origin+'/demo/')+'&cd[content_name]=demonstracao'+(fbp?'&fbp='+fbp:'')+(fbc?'&fbc='+fbc:'');
    }catch(e){}
  }
  document.addEventListener('click',function(ev){
    var t=ev.target,d=t.closest&&t.closest('[data-dm]');
    if(d){acao(d.getAttribute('data-dm'),ev);return}
    /* durante o tour, só o alvo destacado responde */
    if(passo>=0&&ev.isTrusted){
      var s=P[passo],a=s.alvo&&s.alvo(),ar=a&&s.area(a);
      if(el('dm-folha')||t.closest('#msgbox'))return;
      var bt=t.closest('button,a');
      if(s.info||!ar||!bt||!ar.contains(bt)||(!s.qualquer&&bt!==a)){
        ev.preventDefault();ev.stopPropagation();
        var c=el('dm-card');if(c){c.classList.remove('tremer');void c.offsetWidth;c.classList.add('tremer')}
        return;
      }
    }
    var l=t.closest&&t.closest('a[href]');
    if(l&&/^https:\/\/(wa\.me|pay\.kiwify)/.test(l.href)){ev.preventDefault();ev.stopPropagation();window.__demoLink(l.href);return}
    if(passo<0&&!el('dm-folha')&&t.closest('#app,#nav,#drawer')&&++toques===14&&!convidou)setTimeout(convite,900);
  },true);

  /* começa quando o app terminar de abrir */
  contar('demo');
  var esp=setInterval(function(){if(loaded&&!el('splash')){clearInterval(esp);inicio()}},80);
})();

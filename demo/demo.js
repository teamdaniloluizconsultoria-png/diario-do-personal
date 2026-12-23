/* Demonstração do app: armazenamento em memória, alunos inventados e servidor de mentira (nada sai do aparelho).
   Carregado por /demo/index.html antes do app. Dados fictícios, sempre em relação ao dia de hoje. */
(function(){
  /* ---------- armazenamento em memória ---------- */
  function Mem(){this._={}}
  Mem.prototype={getItem:function(k){return Object.prototype.hasOwnProperty.call(this._,k)?this._[k]:null},setItem:function(k,v){this._[k]=String(v)},removeItem:function(k){delete this._[k]},key:function(i){return Object.keys(this._)[i]||null},clear:function(){this._={}}};
  Object.defineProperty(Mem.prototype,'length',{get:function(){return Object.keys(this._).length}});
  window.__demoLS=new Mem();window.__demoSS=new Mem();
  try{var tm=window.localStorage.getItem('diario_personal_theme');if(tm)window.__demoLS.setItem('diario_personal_theme',tm)}catch(e){}
  ['u1','s0'].forEach(function(u){window.__demoLS.setItem('diario_metas_ok_'+u,'1');window.__demoLS.setItem('diario_lemb_convite_'+u,String(Date.now()+9e9))});

  /* ---------- dados ---------- */
  function p2(n){return (n<10?'0':'')+n}
  function iso(d){return d.getFullYear()+'-'+p2(d.getMonth()+1)+'-'+p2(d.getDate())}
  function dia(n){var d=new Date();d.setDate(d.getDate()+n);return d}
  var HJ=new Date(),HD=HJ.getDate(),MES=iso(HJ).slice(0,7),D={};
  /* nome, dias da semana, hora, valor, dia do vencimento, pago */
  var hojeV=Math.min(HD,28),atrV=HD>5?Math.min(HD-4,24):0,fut=function(n){return HD+n<=28?HD+n:28};
  var G=[
    ['Camila Duarte',[1,3,5],'06',450,hojeV===10?11:10,1],
    ['Bruno Lima',[1,3,5],'07',380,hojeV===5?6:5,1],
    ['Fernanda Rocha',[1,3,5],'08',520,hojeV,0],
    ['Marcos Vieira',[1,3,5],'09',400,hojeV===8?9:8,1],
    ['Pedro Alves',[1,3,5],'17',600,atrV||1,atrV?0:1],
    ['Renata Costa',[1,3,5],'18',350,fut(4),HD>24?1:0],
    ['Lucas Pereira',[1,3,5],'19',480,hojeV===1?2:1,1],
    ['Ana Paula Souza',[2,4],'06',320,hojeV===7?6:7,1],
    ['Rafael Nunes',[2,4],'07',340,hojeV,0],
    ['Júlia Martins',[2,4],'08',300,hojeV===10?9:10,1],
    ['Diego Ramos',[2,4],'18',300,fut(6),HD>22?1:0],
    ['Patrícia Gomes',[2,4],'19',330,hojeV===5?4:5,1]
  ];
  D.personais=[{user_id:'u1',nome_profissional:'Carol Mendes',whatsapp:'11900000000',pix_key:'carol@exemplo.com',piloto_ate:iso(dia(29)),ativo:true,is_super_admin:false,plano:'piloto',assinatura_ate:null,assinatura_status:null}];
  D.alunos=[];D.aulas=[];D.contatos=[];D.codigos_acesso=[];D.pagamentos=[];D.presencas=[];D.reposicoes=[];D.creditos_motivos=[];D.vinculos=[];
  G.forEach(function(g,i){
    var id='a'+i,dias=g[1].slice();
    if(HJ.getDay()===6&&i>6)dias.push(6);      /* sábado e domingo também têm aula, para a tela nunca abrir vazia */
    if(HJ.getDay()===0&&i<5)dias.push(0);
    D.alunos.push({id:id,personal_id:'u1',nome:g[0],tipo:'presencial',valor:g[3],venc:g[4],pausa_inicio:null,pausa_fim:null,convite_em:iso(dia(-40))+'T10:00:00Z'});
    D.contatos.push({personal_id:'u1',aluno_id:id,telefone:'119000000'+p2(i)});
    D.codigos_acesso.push({personal_id:'u1',aluno_id:id,codigo:String(482100+i)});
    D.vinculos.push({user_id:'s'+i,aluno_id:id,personal_id:'u1'});
    dias.forEach(function(d){D.aulas.push({id:'c'+i+'_'+d,personal_id:'u1',aluno_id:id,dow:d,hora:g[2]+':00:00'})});
    if(g[5])D.pagamentos.push({personal_id:'u1',aluno_id:id,mes:MES});
    /* presenças das últimas 7 semanas; uma falta sem aviso aqui e ali */
    for(var n=1;n<50;n++){var dt=dia(-n);if(g[1].indexOf(dt.getDay())>=0)D.presencas.push({personal_id:'u1',aluno_id:id,data:iso(dt),hora:g[2]+':00:00',status:((n*7+i*5)%29===0)?'f':'p',is_reposicao:false,sem_credito:false})}
  });
  /* Bruno faltou avisando e já remarcou; Júlia ainda vai marcar */
  function ultima(i){var n=2;while(G[i][1].indexOf(dia(-n).getDay())<0)n++;return iso(dia(-n))}
  function faltou(i,data,hora){
    var f=ultima(i),h=G[i][2]+':00:00';
    D.presencas.forEach(function(x){if(x.aluno_id==='a'+i&&x.data===f)x.status='j'});
    D.reposicoes.push({id:'r'+i,personal_id:'u1',aluno_id:'a'+i,falta_data:f,falta_hora:h,data:data,hora:hora,origem:'falta',validade:null});
  }
  var LIB={0:[],1:['10:00','11:00','15:00','16:00'],2:['10:00','11:00','15:00','16:00'],3:['10:00','11:00','15:00'],4:['09:00','10:00','15:00','16:00'],5:['10:00','11:00','15:00'],6:['10:00','11:00']};
  var nb=1;while(!LIB[dia(nb).getDay()].length)nb++;
  faltou(1,iso(dia(nb)),LIB[dia(nb).getDay()][0]+':00');faltou(9,null,null);
  var on=dia(-1),ds=p2(on.getDate())+'/'+p2(on.getMonth()+1);
  D.app_config=[{personal_id:'u1',chave:'rep_slots_dow',valor:JSON.stringify(LIB)},{personal_id:'u1',chave:'aluno_feed',valor:JSON.stringify([
    {id:'f1',aluno:'Bruno Lima',msg:'Agendou uma reposição.',hora:ds+' 20:14',read:true},{id:'f2',aluno:'Júlia Martins',msg:'Avisou que vai faltar.',hora:ds+' 07:32',read:true}])}];
  D.metas_concluidas=[{user_id:'u1',meta:'app_instalado'},{user_id:'s0',meta:'app_instalado'}];
  D.push_inscricoes=[{user_id:'u1'},{user_id:'s0'}];

  /* ---------- servidor de mentira ---------- */
  var SESS={user:{id:'u1',email:'carol@exemplo.com'},access_token:'demo'},cbs=[],seq=100;
  function wait(){return new Promise(function(r){setTimeout(r,50)})}
  function clone(o){return JSON.parse(JSON.stringify(o))}
  function T(t){return D[t]||(D[t]=[])}
  function meuAluno(){var v=SESS&&T('vinculos').filter(function(x){return x.user_id===SESS.user.id})[0];return v?v.aluno_id:null}
  function dono(){return !!SESS&&SESS.user.id==='u1'}
  function ve(t,r){ /* o aluno só enxerga o que é dele, como no app de verdade */
    if(dono())return true;
    var a=meuAluno();
    if(t==='alunos')return r.id===a;
    if(/^(aulas|reposicoes|presencas|pagamentos|vinculos)$/.test(t))return r.aluno_id===a;
    return !/^(contatos|codigos_acesso|creditos_motivos)$/.test(t);
  }
  function Q(t){this.t=t;this.op='select';this.f=[];this.um=false;this.ret=false}
  Q.prototype={
    select:function(){if(this.op!=='select')this.ret=true;return this},
    eq:function(c,v){this.f.push(function(r){return !(c in r)||String(r[c])===String(v)});return this},
    in:function(c,l){this.f.push(function(r){return l.indexOf(r[c])>=0});return this},
    gte:function(c,v){this.f.push(function(r){return !(c in r)||r[c]>=v});return this},
    lt:function(c,v){this.f.push(function(r){return !(c in r)||r[c]<v});return this},
    order:function(){return this},limit:function(){return this},
    single:function(){this.um=true;return this},maybeSingle:function(){this.um=true;return this},
    insert:function(p){this.op='insert';this.p=p;return this},upsert:function(p){this.op='upsert';this.p=p;return this},
    update:function(p){this.op='update';this.p=p;return this},delete:function(){this.op='delete';return this},
    run:function(){
      var s=this,rows=T(s.t),out,bate=function(r){return ve(s.t,r)&&s.f.every(function(f){return f(r)})};
      if(s.op==='select')out=rows.filter(bate).map(clone);
      else if(s.op==='update'){out=[];rows.forEach(function(r){if(bate(r)){Object.assign(r,s.p);out.push(clone(r))}})}
      else if(s.op==='delete'){
        out=rows.filter(bate).map(clone);D[s.t]=rows.filter(function(r){return !bate(r)});
        if(s.t==='alunos')['aulas','contatos','codigos_acesso','pagamentos','presencas','reposicoes'].forEach(function(t){D[t]=T(t).filter(function(r){return !out.some(function(o){return o.id===r.aluno_id})})});
      }else{
        var ch={contatos:['aluno_id'],pagamentos:['aluno_id','mes'],app_config:['personal_id','chave']}[s.t]||['id'];
        out=(Array.isArray(s.p)?s.p:[s.p]).map(function(x){
          var r=clone(x);
          var ex=ch[0]==='id'&&!r.id?null:rows.filter(function(y){return ch.every(function(k){return String(y[k])===String(r[k])})})[0];
          if(ex){Object.assign(ex,r);return clone(ex)}
          if(!r.id&&/^(alunos|aulas|reposicoes)$/.test(s.t))r.id=s.t.charAt(0)+'n'+(++seq);
          rows.push(r);
          if(s.t==='alunos')T('codigos_acesso').push({personal_id:'u1',aluno_id:r.id,codigo:String(100000+Math.floor(Math.random()*899999))});
          return clone(r);
        });
      }
      if(s.um)return {data:out[0]||null,error:null};
      return {data:s.op==='select'||s.ret?out:null,error:null};
    },
    then:function(ok,err){var s=this;return wait().then(function(){return s.run()}).then(ok,err)}
  };
  function reg(a){
    var h=String(a.p_hora).slice(0,5)+':00',eh=function(r){return r.aluno_id===a.p_aluno_id&&r.data===a.p_data&&r.hora===h};
    D.presencas=T('presencas').filter(function(r){return !eh(r)});
    if(a.p_status)D.presencas.push({personal_id:'u1',aluno_id:a.p_aluno_id,data:a.p_data,hora:h,status:a.p_status,is_reposicao:!!a.p_is_reposicao,sem_credito:false});
    if(a.p_is_reposicao)return;
    var rep=T('reposicoes'),ex=rep.filter(function(r){return r.aluno_id===a.p_aluno_id&&r.falta_data===a.p_data&&r.falta_hora===h})[0];
    if(a.p_status==='j'&&!ex)rep.push({id:'rn'+(++seq),personal_id:'u1',aluno_id:a.p_aluno_id,falta_data:a.p_data,falta_hora:h,data:null,hora:null,origem:'falta',validade:null});
    if(a.p_status!=='j'&&ex&&!ex.data)D.reposicoes=rep.filter(function(r){return r!==ex});
  }
  function ocupacao(){
    var hj=iso(new Date()),o=[];
    T('aulas').forEach(function(x){var a=T('alunos').filter(function(y){return y.id===x.aluno_id})[0]||{};o.push({kind:'fixa',dow:x.dow,data:null,hora:x.hora,pausa_de:a.pausa_inicio||null,pausa_ate:a.pausa_fim||null})});
    T('presencas').forEach(function(x){if(x.status==='j'&&!x.is_reposicao&&x.data>=hj)o.push({kind:'liberada',data:x.data,hora:x.hora})});
    T('reposicoes').forEach(function(x){if(x.data&&x.data>=hj)o.push({kind:'rep',data:x.data,hora:x.hora})});
    return o;
  }
  var RPC={
    meu_perfil_personal:function(){return dono()?clone(D.personais[0]):null},
    registrar_presenca:function(a){reg(a)},
    agenda_ocupacao_personal:ocupacao,
    agendar_reposicao:function(a){T('reposicoes').forEach(function(r){if(r.id===a.p_reposicao_id){r.data=a.p_data;r.hora=String(a.p_hora).slice(0,5)+':00'}})},
    desmarcar_reposicao:function(a){T('reposicoes').forEach(function(r){if(r.id===a.p_reposicao_id){r.data=null;r.hora=null}})},
    conceder_creditos:function(a){for(var i=0;i<a.p_qtd;i++){var id='mn'+(++seq);T('reposicoes').push({id:id,personal_id:'u1',aluno_id:a.p_aluno_id,falta_data:null,falta_hora:null,data:null,hora:null,origem:'manual',validade:a.p_validade});if(a.p_motivo)T('creditos_motivos').push({reposicao_id:id,personal_id:'u1',motivo:a.p_motivo})}return a.p_qtd},
    fechar_agenda:function(a){
      var n=0,d=new Date(a.p_ini+'T12:00:00'),v=new Date(a.p_fim+'T12:00:00');v.setDate(v.getDate()+(a.p_dias||30));
      for(;iso(d)<=a.p_fim;d.setDate(d.getDate()+1)){
        var ds=iso(d);T('dias_fechados').push({personal_id:'u1',data:ds,motivo:a.p_motivo,repoe:!!a.p_repor});
        if(a.p_repor)T('aulas').forEach(function(x){
          if(x.dow!==d.getDay()||new Date(ds+'T'+x.hora)<=new Date()||T('presencas').some(function(q){return q.aluno_id===x.aluno_id&&q.data===ds&&q.hora===x.hora&&!q.is_reposicao}))return;
          n++;T('reposicoes').push({id:'fc'+(++seq),personal_id:'u1',aluno_id:x.aluno_id,falta_data:null,falta_hora:null,data:null,hora:null,origem:'manual',validade:iso(v),fechado_data:ds});
        });
      }
      return n;
    },
    reabrir_agenda:function(a){
      var no=function(d){return d>=a.p_ini&&d<=a.p_fim};
      D.dias_fechados=T('dias_fechados').filter(function(r){return !no(r.data)});
      D.reposicoes=T('reposicoes').filter(function(r){return !(r.fechado_data&&no(r.fechado_data)&&!r.data)});
      return T('reposicoes').filter(function(r){return r.fechado_data&&no(r.fechado_data)}).length;
    },
    remover_credito:function(a){D.reposicoes=T('reposicoes').filter(function(r){return r.id!==a.p_reposicao_id})},
    notificar_personal:function(a){
      var c=T('app_config').filter(function(x){return x.chave==='aluno_feed'})[0],al=T('alunos').filter(function(x){return x.id===a.p_aluno_id})[0],n=new Date(),l=JSON.parse(c.valor);
      l.unshift({id:'fn'+(++seq),aluno:al?al.nome:'',msg:a.p_texto,hora:p2(n.getDate())+'/'+p2(n.getMonth()+1)+' '+p2(n.getHours())+':'+p2(n.getMinutes()),read:false});
      c.valor=JSON.stringify(l.slice(0,40));
    },
    atualizar_perfil_personal:function(a){Object.assign(D.personais[0],{nome_profissional:a.p_nome_profissional,whatsapp:a.p_whatsapp,pix_key:a.p_pix_key})},
    lembretes_alunos_ativos:function(){return [{aluno_id:'a0'},{aluno_id:'a1'},{aluno_id:'a7'},{aluno_id:'a9'}]},
    registrar_meta:function(){return true}
  };
  var canal={on:function(){return canal},subscribe:function(){return canal}};
  window.supabase={createClient:function(){return {
    auth:{
      getSession:function(){return Promise.resolve({data:{session:SESS}})},
      refreshSession:function(){return Promise.resolve({data:{session:SESS}})},
      getUser:function(){return Promise.resolve({data:{user:SESS.user}})},
      updateUser:function(){return Promise.resolve({data:{},error:null})},
      onAuthStateChange:function(cb){cbs.push(cb);return {data:{subscription:{unsubscribe:function(){}}}}},
      signOut:function(){return Promise.resolve({})}
    },
    from:function(t){return new Q(t)},
    rpc:function(n,a){
      var pr=wait().then(function(){var r=RPC[n]?RPC[n](a||{}):null;return {data:r===undefined?null:r,error:null}});
      pr.single=pr.maybeSingle=function(){return pr};return pr;
    },
    channel:function(){return canal},removeChannel:function(){}
  }}};
  /* troca de celular na demonstração: 'p' = Personal (Carol), 'a' = aluna (Camila) */
  window.__demoSessao=function(papel){
    SESS=papel==='a'?{user:{id:'s0',email:'camila@exemplo.com'},access_token:'demo'}:{user:{id:'u1',email:'carol@exemplo.com'},access_token:'demo'};
    cbs.forEach(function(cb){cb('SIGNED_IN',SESS)});
  };
  /* links externos: WhatsApp vira prévia da mensagem (desenhada pelo tour.js) */
  window.demoAbrir=function(url){if(window.__demoLink)window.__demoLink(String(url||''));return null};
})();

/* Supabase simulado e com estado, só para gravar os vídeos tutoriais (dados fictícios). */
(function(){
  var D = window.__DADOS;
  var seq = 1000;
  function uid(p){ seq++; return (p||'x') + seq; }
  function wait(){ return new Promise(function(r){ setTimeout(r, 90); }); }
  function code6(){ return String(100000 + Math.floor(Math.random()*899999)); }
  function clone(o){ return JSON.parse(JSON.stringify(o)); }
  function tbl(t){ if(!D[t]) D[t] = []; return D[t]; }

  function Q(t){
    this.t = t; this.op = 'select'; this.f = []; this.payload = null; this.one = false; this.maybe = false; this.ret = false; this.conf = null;
  }
  Q.prototype.select = function(){ if(this.op !== 'select') this.ret = true; return this; };
  Q.prototype.eq = function(c, v){ this.f.push(function(r){ return !(c in r) || String(r[c]) === String(v); }); return this; };
  Q.prototype.in = function(c, arr){ this.f.push(function(r){ return arr.indexOf(r[c]) >= 0; }); return this; };
  Q.prototype.gte = function(c, v){ this.f.push(function(r){ return !(c in r) || r[c] >= v; }); return this; };
  Q.prototype.lt = function(c, v){ this.f.push(function(r){ return !(c in r) || r[c] < v; }); return this; };
  Q.prototype.order = function(){ return this; };
  Q.prototype.limit = function(){ return this; };
  Q.prototype.single = function(){ this.one = true; return this; };
  Q.prototype.maybeSingle = function(){ this.maybe = true; return this; };
  Q.prototype.insert = function(p){ this.op = 'insert'; this.payload = p; return this; };
  Q.prototype.upsert = function(p, o){ this.op = 'upsert'; this.payload = p; this.conf = o && o.onConflict; return this; };
  Q.prototype.update = function(p){ this.op = 'update'; this.payload = p; return this; };
  Q.prototype.delete = function(){ this.op = 'delete'; return this; };
  Q.prototype.match = function(r){ return this.f.every(function(fn){ return fn(r); }); };
  Q.prototype.run = function(){
    var self = this, rows = tbl(this.t), out;
    if(this.op === 'select'){
      out = rows.filter(function(r){ return self.match(r); }).map(clone);
    } else if(this.op === 'insert' || this.op === 'upsert'){
      var list = Array.isArray(this.payload) ? this.payload : [this.payload];
      out = list.map(function(p){
        var r = clone(p);
        var keys = { alunos:['id'], aulas:['id'], contatos:['aluno_id'], codigos_acesso:['aluno_id'], pagamentos:['aluno_id','mes'], app_config:['personal_id','chave'], presencas:['aluno_id','data','hora'] }[self.t] || ['id'];
        if(self.op === 'upsert'){
          var ex = rows.find(function(x){ return keys.every(function(k){ return String(x[k]) === String(r[k]); }); });
          if(ex){ Object.assign(ex, r); return clone(ex); }
        }
        if(!r.id && (self.t === 'alunos' || self.t === 'aulas' || self.t === 'reposicoes')) r.id = uid(self.t[0]);
        rows.push(r);
        if(self.t === 'alunos'){
          tbl('codigos_acesso').push({ personal_id: r.personal_id, aluno_id: r.id, codigo: code6() });
        }
        return clone(r);
      });
    } else if(this.op === 'update'){
      out = [];
      rows.forEach(function(r){ if(self.match(r)){ Object.assign(r, self.payload); out.push(clone(r)); } });
    } else if(this.op === 'delete'){
      out = rows.filter(function(r){ return self.match(r); }).map(clone);
      D[this.t] = rows.filter(function(r){ return !self.match(r); });
      if(this.t === 'alunos'){
        var ids = out.map(function(r){ return r.id; });
        ['aulas','contatos','codigos_acesso','pagamentos','presencas','reposicoes'].forEach(function(t){
          D[t] = tbl(t).filter(function(r){ return ids.indexOf(r.aluno_id) < 0; });
        });
      }
    }
    var data = out;
    if(this.one || this.maybe) data = out[0] || null;
    if(this.op !== 'select' && !this.ret && !this.one && !this.maybe) data = null;
    return { data: data, error: null };
  };
  Q.prototype.then = function(ok, err){
    var self = this;
    return wait().then(function(){ return self.run(); }).then(ok, err);
  };

  function rpc(name, a){
    /* igual ao supabase-js: a resposta aceita .single() / .maybeSingle() */
    var pr = rpcExec(name, a);
    pr.single = pr.maybeSingle = function(){ return pr; };
    return pr;
  }
  function rpcExec(name, a){
    return wait().then(function(){
      if(name === 'registrar_presenca'){
        var hora = String(a.p_hora).slice(0,5) + ':00';
        var pr = tbl('presencas'), al = tbl('alunos').find(function(x){ return x.id === a.p_aluno_id; });
        var pid = al ? al.personal_id : 'u1';
        D.presencas = pr.filter(function(r){ return !(r.aluno_id === a.p_aluno_id && r.data === a.p_data && r.hora === hora); });
        /* prazo do aviso de falta (igual a registrar_presenca): aluno em cima da hora = sem crédito */
        var semCred = false;
        var souAluno = !(window.__SESS && window.__SESS.user && window.__SESS.user.id === pid);
        if(a.p_status === 'j' && !a.p_is_reposicao && souAluno){
          var cfgH = tbl('app_config').find(function(c){ return c.personal_id === pid && c.chave === 'falta_antecedencia_horas'; });
          var hz = cfgH ? (parseInt(cfgH.valor, 10) || 0) : 0;
          var pd = a.p_data.split('-'), ph = hora.split(':');
          if(hz > 0 && new Date(+pd[0], +pd[1]-1, +pd[2], +ph[0], +ph[1]).getTime() - Date.now() < hz * 3600000) semCred = true;
        }
        if(a.p_status) D.presencas.push({ personal_id: pid, aluno_id: a.p_aluno_id, data: a.p_data, hora: hora, status: a.p_status, is_reposicao: !!a.p_is_reposicao, sem_credito: semCred });
        if(!a.p_is_reposicao && !semCred){
          var rep = tbl('reposicoes');
          var ex = rep.find(function(r){ return r.aluno_id === a.p_aluno_id && r.falta_data === a.p_data && r.falta_hora === hora; });
          if(a.p_status === 'j' && !ex) rep.push({ id: uid('r'), personal_id: pid, aluno_id: a.p_aluno_id, falta_data: a.p_data, falta_hora: hora, data: null, hora: null });
          if(a.p_status !== 'j' && ex && !ex.data) D.reposicoes = rep.filter(function(r){ return r !== ex; });
        }
        return { data: null, error: null };
      }
      if(name === 'agenda_ocupacao_personal' || name === 'admin_resumo_personais') return { data: [], error: null };
      if(name === 'agendar_reposicao'){
        var r = tbl('reposicoes').find(function(x){ return x.id === a.p_reposicao_id; });
        if(r){ r.data = a.p_data; r.hora = String(a.p_hora).slice(0,5) + ':00'; }
        return { data: null, error: null };
      }
      if(name === 'desmarcar_reposicao'){
        var r2 = tbl('reposicoes').find(function(x){ return x.id === a.p_reposicao_id; });
        if(r2){ r2.data = null; r2.hora = null; }
        return { data: null, error: null };
      }
      if(name === 'meu_perfil_personal'){
        var eu = SESS && tbl('personais').find(function(x){ return x.user_id === SESS.user.id; });
        return { data: eu ? clone(eu) : null, error: null };
      }
      if(name === 'conceder_creditos'){
        for(var i = 0; i < a.p_qtd; i++){
          var mid = uid('m');
          tbl('reposicoes').push({ id: mid, personal_id: 'u1', aluno_id: a.p_aluno_id, falta_data: null, falta_hora: null, data: null, hora: null, origem: 'manual', validade: a.p_validade });
          if(a.p_motivo) tbl('creditos_motivos').push({ reposicao_id: mid, personal_id: 'u1', motivo: a.p_motivo });
        }
        return { data: a.p_qtd, error: null };
      }
      if(name === 'remover_credito'){
        D.reposicoes = tbl('reposicoes').filter(function(r){ return r.id !== a.p_reposicao_id; });
        D.creditos_motivos = tbl('creditos_motivos').filter(function(r){ return r.reposicao_id !== a.p_reposicao_id; });
        return { data: null, error: null };
      }
      if(name === 'fechar_agenda'){
        var isoF = function(x){ return x.getFullYear() + '-' + ('0'+(x.getMonth()+1)).slice(-2) + '-' + ('0'+x.getDate()).slice(-2); };
        var nF = 0, dF = new Date(a.p_ini + 'T12:00:00'), vF = new Date(a.p_fim + 'T12:00:00'); vF.setDate(vF.getDate() + (a.p_dias || 30));
        for(; isoF(dF) <= a.p_fim; dF.setDate(dF.getDate() + 1)){
          var dsF = isoF(dF);
          tbl('dias_fechados').push({ personal_id: 'u1', data: dsF, motivo: a.p_motivo, repoe: !!a.p_repor });
          if(a.p_repor) tbl('aulas').forEach(function(x){
            var hF = String(x.hora).slice(0,5) + ':00';
            if(Number(x.dow) !== dF.getDay() || new Date(dsF + 'T' + hF) <= new Date()) return;
            if(tbl('presencas').some(function(q){ return q.aluno_id === x.aluno_id && q.data === dsF && String(q.hora).slice(0,5) + ':00' === hF && !q.is_reposicao; })) return;
            nF++; tbl('reposicoes').push({ id: uid('fc'), personal_id: 'u1', aluno_id: x.aluno_id, falta_data: null, falta_hora: null, data: null, hora: null, origem: 'manual', validade: isoF(vF), fechado_data: dsF });
          });
        }
        return { data: nF, error: null };
      }
      if(name === 'reabrir_agenda'){
        var noF = function(d){ return d >= a.p_ini && d <= a.p_fim; };
        D.dias_fechados = tbl('dias_fechados').filter(function(r){ return !noF(r.data); });
        D.reposicoes = tbl('reposicoes').filter(function(r){ return !(r.fechado_data && noF(r.fechado_data) && !r.data); });
        return { data: 0, error: null };
      }
      if(name === 'claim_code_v2'){
        var c = tbl('codigos_acesso').find(function(x){ return x.codigo === a.p_codigo; });
        if(!c || !SESS) return { data: { erro: 'Código inválido.' }, error: null };
        tbl('vinculos').push({ user_id: SESS.user.id, aluno_id: c.aluno_id, personal_id: c.personal_id });
        return { data: { aluno_id: c.aluno_id }, error: null };
      }
      return { data: null, error: null };
    });
  }

  var SESS = window.__SESS === undefined ? { user: { id: 'u1', email: 'ricardo@exemplo.com' }, access_token: 'x' } : window.__SESS;
  var cbs = [];
  var ch = { on: function(){ return ch; }, subscribe: function(){ return ch; } };
  window.supabase = { createClient: function(){
    return {
      auth: {
        getSession: function(){ return Promise.resolve({ data: { session: SESS } }); },
        onAuthStateChange: function(cb){ cbs.push(cb); return { data: { subscription: { unsubscribe: function(){} } } }; },
        signOut: function(){ SESS = null; cbs.forEach(function(cb){ cb('SIGNED_OUT', null); }); return Promise.resolve({}); },
        getUser: function(){ return Promise.resolve({ data: { user: SESS && SESS.user } }); },
        signUp: function(o){ return wait().then(function(){ return { data: { session: null, user: { id: window.__NOVO_UID || 's9', email: o.email } }, error: null }; }); },
        signInWithPassword: function(o){ return wait().then(function(){
          SESS = { user: { id: window.__NOVO_UID || 's9', email: o.email }, access_token: 'y' };
          cbs.forEach(function(cb){ cb('SIGNED_IN', SESS); });
          return { data: { session: SESS, user: SESS.user }, error: null };
        }); },
        resend: function(){ return Promise.resolve({ error: null }); }
      },
      from: function(t){ return new Q(t); },
      rpc: rpc,
      channel: function(){ return ch; },
      removeChannel: function(){}
    };
  } };
})();

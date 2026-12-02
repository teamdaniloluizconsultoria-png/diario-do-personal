// Grava a tela do app (Supabase simulado) sincronizada com a narração.
// Uso: node rec.js <video> <inicios_json> <saida_dir>
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const VID = process.argv[2];
const INICIOS = JSON.parse(process.argv[3]);      // início (s) de cada fala no áudio
const DUR_AUDIO = parseFloat(process.argv[4]);
const OUT = process.argv[5];
const LEAD = 1.0;   // segundos de tela antes da narração
const TAIL = 1.6;   // segundos depois da narração

const HORA = { v1: '09:10', v2: '09:10', v3: '09:10', v4: '09:10', v5: '18:40', v6: '09:10', v7: '10:05', v8: '09:10', a1: '06:10', a2: '09:10', a3: '09:10' }[VID];
const ALUNO = VID[0] === 'a';
// sessão: personal (u1), aluno Camila já vinculado (s1) ou ninguém logado (primeiro acesso)
const SESSAO = VID === 'a3' ? null : (ALUNO ? { user: { id: 's1', email: 'camila@email.com' }, access_token: 'x' } : undefined);

// ---------- dados fictícios ----------
function dados(){
  const al = (id, nome, valor, venc) => ({ id, personal_id: 'u1', nome, tipo: 'presencial', valor, venc });
  const alunos = [
    al('a1', 'Camila Duarte', 450, 5), al('a2', 'Bruno Alencar', 380, 9), al('a3', 'Fernanda Costa', 520, 10),
    al('a4', 'Tiago Mendes', 450, 5), al('a5', 'Juliana Rocha', 400, 15)
  ];
  if (VID !== 'v1') alunos.push(al('a6', 'Mariana Souza', 250, 10));
  const extra = {};
  if (VID === 'a2') {
    extra.reposicoes = [{ id: 'r1', personal_id: 'u1', aluno_id: 'a1', falta_data: '2026-12-07', falta_hora: '07:00:00', data: null, hora: null },
      { id: 'r0', personal_id: 'u1', aluno_id: 'a1', falta_data: '2026-12-04', falta_hora: '07:00:00', data: null, hora: null }];
    extra.presencas = [{ personal_id: 'u1', aluno_id: 'a1', data: '2026-12-07', hora: '07:00:00', status: 'j', is_reposicao: false },
      { personal_id: 'u1', aluno_id: 'a1', data: '2026-12-04', hora: '07:00:00', status: 'j', is_reposicao: false }];
  }
  const aula = (id, a, dow, h) => ({ id, personal_id: 'u1', aluno_id: a, dow, hora: h + ':00' });
  const aulas = [
    aula('c1', 'a1', 1, '07:00'), aula('c2', 'a1', 3, '07:00'), aula('c3', 'a1', 5, '07:00'),
    aula('c4', 'a2', 1, '08:00'), aula('c5', 'a2', 3, '08:00'),
    aula('c6', 'a3', 3, '10:00'), aula('c7', 'a3', 5, '10:00'),
    aula('c8', 'a4', 2, '18:00'), aula('c9', 'a4', 3, '18:00'), aula('c10', 'a4', 4, '18:00'),
    aula('c11', 'a5', 3, '19:00'), aula('c12', 'a5', 1, '19:00')
  ];
  const tel = { a1: '11987651234', a2: '11976543210', a3: '11965432109', a4: '11954321098', a5: '11943210987', a6: '11988881234' };
  const cod = { a1: '307450', a2: '528193', a3: '740112', a4: '615284', a5: '492731', a6: '836415' };
  return {
    personais: [{ user_id: 'u1', nome_profissional: 'Ricardo Almeida / Personal', whatsapp: '11999998888', pix_key: 'ricardo@pix.com',
      piloto_ate: '2026-12-01', ativo: true, is_super_admin: false, plano: 'mensal', assinatura_ate: '2027-12-31', assinatura_status: 'active' }],
    vinculos: [{ user_id: 's1', aluno_id: 'a1', personal_id: 'u1' }, { user_id: 's2', aluno_id: 'a2', personal_id: 'u1' }],
    app_config: [{ personal_id: 'u1', chave: 'rep_slots_dow', valor: JSON.stringify(VID === 'v4' ? { 2: ['06:00', '12:00'], 4: ['12:00'] } : { 1: ['06:00', '12:00', '18:00'], 3: ['12:00', '17:00'], 4: ['07:00', '12:00', '18:00'], 5: ['06:00', '12:00'] }) },
      { personal_id: 'u1', chave: 'aluno_feed', valor: '[]' }],
    alunos, aulas,
    reposicoes: extra.reposicoes || [], presencas: extra.presencas || [],
    pagamentos: [{ personal_id: 'u1', aluno_id: 'a1', mes: '2026-12' }, { personal_id: 'u1', aluno_id: 'a5', mes: '2026-12' }],
    contatos: alunos.map(a => ({ personal_id: 'u1', aluno_id: a.id, telefone: tel[a.id] })),
    codigos_acesso: alunos.map(a => ({ personal_id: 'u1', aluno_id: a.id, codigo: cod[a.id] }))
  };
}

// ---------- efeitos visuais (toque e destaque) ----------
const FX = `
(function(){
  var css = document.createElement('style');
  css.textContent = '.__tap{position:fixed;z-index:99999;width:46px;height:46px;margin:-23px 0 0 -23px;border-radius:50%;background:rgba(16,185,129,.35);border:3px solid rgba(16,185,129,.95);pointer-events:none;animation:__tap .7s ease-out forwards}'+
   '@keyframes __tap{0%{transform:scale(.4);opacity:1}100%{transform:scale(1.5);opacity:0}}'+
   '.__hl{outline:3px solid #10B981 !important;outline-offset:3px;border-radius:14px;transition:outline-color .3s}';
  document.addEventListener('DOMContentLoaded', function(){ document.head.appendChild(css); });
  window.__tapAt = function(x, y){ var d = document.createElement('div'); d.className = '__tap'; d.style.left = x + 'px'; d.style.top = y + 'px'; document.body.appendChild(d); setTimeout(function(){ d.remove(); }, 800); };
  document.addEventListener('pointerdown', function(e){ window.__tapAt(e.clientX, e.clientY); }, true);
  window.open = function(url){ window.__waUrl = url; return null; };
  try { localStorage.setItem('diario_personal_theme', 'light'); } catch(e) {}
})();`;

(async () => {
  const browser = await chromium.launch({ args: ['--lang=pt-BR', '--force-device-scale-factor=2'], env: { ...process.env, LANG: 'pt_BR.UTF-8', LANGUAGE: 'pt_BR:pt', LC_ALL: 'pt_BR.UTF-8' } });
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, locale: 'pt-BR', timezoneId: 'America/Sao_Paulo', colorScheme: 'light', hasTouch: false });
  const page = await ctx.newPage();
  const erros = [];
  page.on('pageerror', e => erros.push(e.message));
  const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
  await page.route('**/*', async r => {
    const u = r.request().url();
    if (u.includes('supabase-js')) return r.fulfill({ contentType: 'application/javascript', body: 'window.__DADOS=' + JSON.stringify(dados()) + ';\n' + mock });
    if (u.startsWith('http://localhost')) {
      if (/\/login\/$/.test(u)) { const resp = await r.fetch(); let body = await resp.text(); body = body.replace(/ integrity="[^"]*"/g, ''); return r.fulfill({ response: resp, body }); }
      return r.continue();
    }
    return r.abort();
  });
  await page.addInitScript(FX);
  if (SESSAO !== undefined) await page.addInitScript(s => { window.__SESS = s; window.__NOVO_UID = 's9'; }, SESSAO);
  await page.clock.setFixedTime(new Date(`2026-12-09T${HORA}:00-03:00`));
  await page.goto('http://localhost:8765/login/');
  await page.waitForSelector(VID === 'a3' ? '#auth-email' : '.tab-btn');
  await page.waitForTimeout(800);

  // ---------- helpers ----------
  const sleep = ms => page.waitForTimeout(ms);
  async function ver(loc) { await loc.evaluate(el => el.scrollIntoView({ behavior: 'smooth', block: 'center' })); await sleep(700); }
  async function tap(loc, opt = {}) { loc = loc.first(); if (!opt.semScroll) await ver(loc); await sleep(250); await loc.click(); await sleep(opt.depois ?? 500); }
  async function digitar(sel, txt, rapido) { const l = page.locator(sel); if (!rapido) await ver(l); await l.click(); await l.pressSequentially(txt, { delay: rapido ? 38 : 75 }); await sleep(rapido ? 120 : 250); }
  async function destaque(loc, ms = 1800) { loc = loc.first(); await ver(loc); await loc.evaluate(el => el.classList.add('__hl')); await sleep(ms); await loc.evaluate(el => el.classList.remove('__hl')); }
  async function sóToque(loc) { loc = loc.first(); await ver(loc); const b = await loc.boundingBox(); await page.evaluate(([x, y]) => window.__tapAt(x, y), [b.x + b.width / 2, b.y + b.height / 2]); await sleep(600); }
  async function topo() { await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'smooth' })); await sleep(600); }
  const aba = nome => page.locator('.tab-btn', { hasText: nome });
  const card = txt => page.locator('#app .card', { hasText: txt });
  const btnNoCard = (txt, btn) => card(txt).locator('button', { hasText: btn });

  async function whatsapp() {
    const url = await page.evaluate(() => window.__waUrl || '');
    const texto = decodeURIComponent((url.split('text=')[1] || '').replace(/\+/g, ' '));
    await page.evaluate((t) => {
      const o = document.createElement('div');
      o.id = '__wa';
      o.innerHTML = '<div class="h"><span class="bk">‹</span><span class="av">M</span><div><b>Mariana Souza</b><small>online</small></div></div>' +
        '<div class="c"><div class="bub" id="__bub"></div></div>' +
        '<div class="in"><div class="tx" id="__tx"></div><span class="snd" id="__snd">➤</span></div>';
      const st = document.createElement('style');
      st.textContent = '#__wa{position:fixed;inset:0;z-index:9999;display:flex;flex-direction:column;background:#ECE5DD;font:15px -apple-system,system-ui,sans-serif;animation:__in .35s ease-out}' +
        '@keyframes __in{from{transform:translateY(100%)}to{transform:none}}' +
        '#__wa .h{display:flex;align-items:center;gap:10px;padding:48px 14px 12px;background:#075E54;color:#fff}#__wa .h small{display:block;opacity:.8;font-size:12px}' +
        '#__wa .bk{font-size:28px;line-height:1}#__wa .av{width:36px;height:36px;border-radius:50%;background:#cfd8dc;color:#37474f;display:grid;place-items:center;font-weight:700}' +
        '#__wa .c{flex:1;overflow:hidden;padding:14px;display:flex;flex-direction:column;justify-content:flex-end}' +
        '#__wa .bub{display:none;align-self:flex-end;max-width:86%;background:#DCF8C6;border-radius:10px 2px 10px 10px;padding:8px 10px;white-space:pre-wrap;font-size:13.5px;line-height:1.35;box-shadow:0 1px 1px rgba(0,0,0,.12)}' +
        '#__wa .in{display:flex;align-items:flex-end;gap:8px;padding:8px 10px 26px;background:#F0F0F0}' +
        '#__wa .tx{flex:1;background:#fff;border-radius:18px;padding:9px 12px;max-height:330px;overflow:hidden;white-space:pre-wrap;font-size:13.5px;line-height:1.35}' +
        '#__wa .snd{width:44px;height:44px;border-radius:50%;background:#00A884;color:#fff;display:grid;place-items:center;font-size:18px;flex:0 0 44px}';
      document.head.appendChild(st); document.body.appendChild(o);
      document.getElementById('__tx').textContent = t;
      document.getElementById('__bub').textContent = t;
    }, texto);
  }
  async function caixaEmail() {
    await page.evaluate(() => {
      const o = document.createElement('div');
      o.id = '__mail';
      o.innerHTML = '<div class="h"><b>Caixa de entrada</b></div>' +
        '<div class="m"><div class="de"><span class="av">D</span><div><b>Diário do Personal</b><small>para mim · agora</small></div></div>' +
        '<div class="as">Confirme seu e-mail · Diário do Personal</div>' +
        '<div class="cx"><div class="top"><small>GESTÃO &amp; PERFORMANCE</small><b>Diário do Personal</b></div>' +
        '<div class="cp"><h3>Confirme seu e-mail</h3><p>Falta só um passo para começar a usar o <b>Diário do Personal</b>. Toque no botão abaixo para confirmar que este e-mail é seu:</p>' +
        '<span class="bt" id="__conf">Confirmar e-mail</span></div></div></div>';
      const st = document.createElement('style');
      st.textContent = '#__mail{position:fixed;inset:0;z-index:9999;background:#fff;font:15px -apple-system,system-ui,sans-serif;color:#111318;animation:__in .35s ease-out;overflow:hidden}' +
        '@keyframes __in{from{transform:translateY(100%)}to{transform:none}}' +
        '#__mail .h{padding:52px 18px 12px;border-bottom:1px solid #eee;font-size:20px}#__mail .m{padding:16px 18px}' +
        '#__mail .de{display:flex;gap:10px;align-items:center}#__mail .de small{display:block;color:#6E6E73;font-size:12.5px}' +
        '#__mail .av{width:38px;height:38px;border-radius:50%;background:#10B981;color:#fff;display:grid;place-items:center;font-weight:800}' +
        '#__mail .as{font-size:19px;font-weight:700;margin:14px 0}#__mail .cx{border-radius:16px;overflow:hidden;border:1px solid #E5E5EA}' +
        '#__mail .top{background:#111318;color:#fff;padding:16px 18px}#__mail .top small{display:block;color:#10B981;font-weight:700;letter-spacing:.12em;font-size:10px}#__mail .top b{font-size:18px}' +
        '#__mail .cp{padding:18px}#__mail .cp h3{margin:0 0 8px;font-size:19px}#__mail .cp p{margin:0 0 16px;line-height:1.5;font-size:14.5px}' +
        '#__mail .bt{display:inline-block;background:#10B981;color:#051B11;font-weight:800;border-radius:999px;padding:12px 22px}';
      document.head.appendChild(st); document.body.appendChild(o);
    });
  }
  async function enviarWhats() {
    await sóToque(page.locator('#__snd'));
    await page.evaluate(() => { document.getElementById('__tx').textContent = ''; document.getElementById('__tx').style.minHeight = '20px'; document.getElementById('__bub').style.display = 'block'; });
  }

  // ---------- roteiro de ações por fala ----------
  const ROTEIRO = {
    v1: [
      async () => { await sleep(1500); await destaque(aba('Alunos'), 1200); },
      async () => { await tap(aba('Alunos')); await digitar('#f-nome', 'Mariana Souza'); await digitar('#f-tel', '11 98888-1234'); },
      async () => { await digitar('#f-valor', '250'); await digitar('#f-venc', '10'); },
      async () => { await tap(page.locator('button', { hasText: 'Salvar aluno' }), { depois: 900 }); },
      async () => { await destaque(card('Mariana Souza'), 4200); }
    ],
    v2: [
      async () => { await tap(aba('Alunos')); await ver(card('Mariana Souza')); },
      async () => { await page.selectOption('#sda6', '1'); await destaque(page.locator('#sda6'), 900); await page.fill('#sha6', '07:00'); await destaque(page.locator('#sha6'), 900); },
      async () => { await tap(btnNoCard('Mariana Souza', 'Adicionar horário'), { depois: 900 }); await destaque(card('Mariana Souza').locator('.chip'), 1200); },
      async () => {
        await page.selectOption('#sda6', '3'); await sleep(500); await tap(btnNoCard('Mariana Souza', 'Adicionar horário'), { depois: 900 });
        await page.selectOption('#sda6', '5'); await sleep(500); await tap(btnNoCard('Mariana Souza', 'Adicionar horário'), { depois: 900 });
        await destaque(card('Mariana Souza').locator('.chip').nth(2), 1500);
      },
      async () => { await sóToque(card('Mariana Souza').locator('.chip button').first()); await destaque(card('Mariana Souza').locator('.chip button').first(), 1600); }
    ],
    v3: [
      async () => { await sleep(1200); await destaque(page.locator('.theme-btn[aria-label="Abrir menu"]'), 1400); },
      async () => { await tap(page.locator('.theme-btn[aria-label="Abrir menu"]'), { semScroll: true, depois: 900 }); await tap(page.locator('.qm-btn', { hasText: 'Convite para o app' }), { semScroll: true, depois: 700 }); },
      async () => { await destaque(page.locator('.qm-preview'), 3500); },
      async () => { await tap(page.locator('.qm-row', { hasText: 'Mariana Souza' }).locator('button'), { depois: 400 }); await whatsapp(); },
      async () => { await sleep(1600); await enviarWhats(); }
    ],
    v4: [
      async () => { await ver(page.locator('#app .card', { hasText: 'Horários disponíveis para reposição' })); },
      async () => { await tap(page.locator('.dow-pills button', { hasText: 'Seg' }), { semScroll: true }); },
      async () => { for (const h of ['06:00', '07:00', '18:00', '19:00']) await tap(page.locator('.slot-tog button', { hasText: h }), { semScroll: true, depois: 450 }); },
      async () => {
        await tap(page.locator('.dow-pills button', { hasText: 'Qua' }), { semScroll: true });
        for (const h of ['12:00', '17:00']) await tap(page.locator('.slot-tog button', { hasText: h }), { semScroll: true, depois: 450 });
        await destaque(page.locator('#app .card', { hasText: 'Horários disponíveis para reposição' }).locator('.tag'), 1500);
      }
    ],
    v5: [
      async () => { await sleep(600); await destaque(card('Camila Duarte'), 1200); await destaque(card('Bruno Alencar'), 1000); },
      async () => { await tap(btnNoCard('Camila Duarte', 'Presente')); },
      async () => { await destaque(btnNoCard('Camila Duarte', 'Presente'), 1300); await tap(btnNoCard('Bruno Alencar', 'Presente')); },
      async () => { await tap(btnNoCard('Fernanda Costa', 'Faltou')); },
      async () => { await topo(); await tap(page.locator('.date button[aria-label="Próximo dia"]'), { semScroll: true, depois: 1400 }); await tap(page.locator('.date button[aria-label="Dia anterior"]'), { semScroll: true, depois: 800 }); }
    ],
    v6: [
      async () => { await ver(card('Tiago Mendes')); await destaque(card('Tiago Mendes'), 2000); },
      async () => { await tap(btnNoCard('Tiago Mendes', 'Falta avisada')); },
      async () => { await destaque(btnNoCard('Tiago Mendes', 'Falta avisada'), 2200); },
      async () => {
        await tap(aba('Reposições'), { semScroll: true, depois: 900 });
        const hd = page.locator('.collapse-hd', { hasText: 'A agendar' });
        await tap(hd, { depois: 800 });
        await destaque(page.locator('#app .card', { hasText: 'Tiago Mendes' }), 2600);
      }
    ],
    a1: [
      async () => { await sleep(500); await destaque(page.locator('.card.hl'), 2500); },
      async () => { await tap(page.locator('.hl-falta button', { hasText: 'Avisar que vou faltar' })); },
      async () => { await destaque(page.locator('.card.hl'), 3500); },
      async () => {
        await tap(aba('Aulas'), { semScroll: true, depois: 900 });
        const c = page.locator('#app .card', { hasText: 'Sexta · 11/12' });
        await ver(c); await sleep(400); await tap(c.locator('button', { hasText: 'Avisar que vou faltar' }), { semScroll: true, depois: 900 });
      },
      async () => { await tap(page.locator('#app .card', { hasText: 'Sexta · 11/12' }).locator('button', { hasText: 'Falta avisada · desfazer' }), { depois: 900 }); }
    ],
    a2: [
      async () => { await sleep(500); await destaque(page.locator('.card.hl'), 3000); },
      async () => {
        await tap(aba('Reposições'), { semScroll: true, depois: 900 });
        await tap(page.locator('button', { hasText: 'Selecionar para agendar' }), { depois: 700 });
      },
      async () => { await tap(page.locator('button[aria-label^="10 de "]'), { depois: 700 }); await destaque(page.locator('.slots'), 1800); },
      async () => { await tap(page.locator('.slots button', { hasText: '18:00' }), { semScroll: true, depois: 1000 }); await destaque(page.locator('#app .card', { hasText: 'Minha reposição' }), 2500); },
      async () => { await destaque(page.locator('.free-hint').first(), 3000); }
    ],
    a3: [
      async () => { await sleep(600); await destaque(page.locator('.login .card'), 2500); },
      async () => {
        await tap(page.locator('button', { hasText: 'Primeiro acesso · Criar conta' }), { semScroll: true, depois: 400 });
        await tap(page.locator('.role-seg button', { hasText: 'Sou Aluno' }), { semScroll: true, depois: 200 });
        await digitar('#auth-email', 'mariana@email.com', true); await digitar('#auth-pass', 'treino123', true);
        await tap(page.locator('button', { hasText: 'Cadastrar como Aluno' }), { semScroll: true, depois: 300 });
      },
      async () => {
        await caixaEmail(); await sleep(1200);
        await sóToque(page.locator('#__conf'));
        await page.evaluate(() => { document.getElementById('__mail').remove(); showMsg('E-mail confirmado! ✅ Agora é só entrar com o seu e-mail e a senha que você criou.'); });
        await sleep(1500); await tap(page.locator('#msgbox button', { hasText: 'OK' }), { semScroll: true, depois: 200 });
      },
      async () => {
        await digitar('#auth-email', 'mariana@email.com', true); await digitar('#auth-pass', 'treino123', true);
        await tap(page.locator('button.b.p', { hasText: 'Entrar' }), { semScroll: true, depois: 600 });
        await page.waitForSelector('#l-code');
        await digitar('#l-code', '836415', true);
        await tap(page.locator('button.b.p', { hasText: 'Entrar' }), { semScroll: true, depois: 600 });
      },
      async () => { await page.waitForSelector('.card.hl'); await destaque(page.locator('.card.hl'), 2500); }
    ],
    v7: [
      async () => { await tap(aba('Pagamentos'), { semScroll: true, depois: 600 }); },
      async () => { await destaque(page.locator('.sum'), 2600); },
      async () => { await tap(btnNoCard('Fernanda Costa', 'Marcar como pago'), { depois: 900 }); },
      async () => { await destaque(card('Fernanda Costa'), 1200); await topo(); await destaque(page.locator('.sum'), 1800); },
      async () => { await tap(btnNoCard('Fernanda Costa', 'Desfazer pagamento'), { depois: 900 }); }
    ],
    v8: [
      async () => {
        await tap(aba('Reposições'), { semScroll: true, depois: 900 });
        await tap(page.locator('.collapse-hd', { hasText: 'Conceder crédito de aula' }), { semScroll: true, depois: 900 });
        await destaque(page.locator('#app .card', { hasText: 'O aluno agenda no app dele' }), 2200);
      },
      async () => { await sleep(2100); await page.fill('#cr-motivo', ''); await digitar('#cr-motivo', 'Aula de antes do app', true); await destaque(page.locator('#cr-motivo'), 2000); },
      async () => { await sleep(1000); await page.fill('#cr-motivo', ''); await digitar('#cr-motivo', 'Aula extra paga à parte', true); await destaque(page.locator('#cr-motivo'), 3000); },
      async () => { await sleep(1000); await page.fill('#cr-motivo', ''); await digitar('#cr-motivo', 'Acordo: repor após os 15 dias', true); await destaque(page.locator('#cr-motivo'), 3800); await page.fill('#cr-motivo', ''); await page.locator('#cr-motivo').evaluate(e => e.blur()); },
      async () => {
        await page.selectOption('#cr-aluno', 'a6'); await destaque(page.locator('#cr-aluno'), 900);
        await page.selectOption('#cr-qtd', '2'); await destaque(page.locator('#cr-qtd'), 900);
        await destaque(page.locator('#cr-val'), 900);
      },
      async () => {
        await digitar('#cr-motivo', 'Aula extra paga à parte', true);
        await destaque(page.locator('#cr-motivo'), 900);
        await destaque(page.locator('#app .card .mut', { hasText: 'O motivo fica só para você' }), 3000);
      },
      async () => {
        await tap(page.locator('button.b.p', { hasText: 'Conceder crédito' }), { depois: 2200 });
        await tap(page.locator('#msgbox button').first(), { semScroll: true, depois: 700 });
        await destaque(page.locator('.swipe-wrap', { hasText: 'Mariana Souza' }).first(), 2600);
      }
    ]
  }[VID];
  if (!ROTEIRO || ROTEIRO.length !== INICIOS.length) throw new Error('roteiro x falas: ' + (ROTEIRO && ROTEIRO.length) + ' / ' + INICIOS.length);

  // ---------- captura (screencast do Chrome, quadros nítidos) ----------
  fs.mkdirSync(OUT + '/frames', { recursive: true });
  const cdp = await ctx.newCDPSession(page);
  const quadros = [];
  let n = 0;
  cdp.on('Page.screencastFrame', async f => {
    const nome = `f${String(n++).padStart(5, '0')}.jpg`;
    fs.writeFileSync(`${OUT}/frames/${nome}`, Buffer.from(f.data, 'base64'));
    quadros.push({ nome, t: f.metadata.timestamp });
    try { await cdp.send('Page.screencastFrameAck', { sessionId: f.sessionId }); } catch (e) {}
  });
  await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 92, everyNthFrame: 1, maxWidth: 780, maxHeight: 1688 });
  await sleep(300);
  const t0 = Date.now() / 1000;
  const atrasos = [];
  for (let i = 0; i < ROTEIRO.length; i++) {
    const alvo = t0 + LEAD + INICIOS[i] + 0.15;
    const agora = Date.now() / 1000;
    if (alvo > agora) await sleep((alvo - agora) * 1000);
    else atrasos.push(`fala ${i + 1}: ${(agora - alvo).toFixed(2)}s atrasada`);
    await ROTEIRO[i]();
  }
  const fim = t0 + LEAD + DUR_AUDIO + TAIL;
  const agora = Date.now() / 1000;
  if (fim > agora) await sleep((fim - agora) * 1000);
  // força um último quadro
  await page.evaluate(() => { document.body.style.outline = '0px solid transparent'; });
  await sleep(200);
  await cdp.send('Page.stopScreencast');
  const tFim = Date.now() / 1000;

  // lista de concatenação com a duração real de cada quadro
  // timestamps do screencast são segundos (relógio de parede), como Date.now()/1000
  let k0 = 0;
  for (let i = 0; i < quadros.length; i++) if (quadros[i].t <= t0) k0 = i;
  quadros.splice(0, k0);
  const offset = 0;
  let txt = '';
  for (let i = 0; i < quadros.length; i++) {
    const ini = i === 0 ? t0 : quadros[i].t - offset;
    const prox = i + 1 < quadros.length ? quadros[i + 1].t - offset : tFim;
    const d = Math.max(0.001, prox - ini);
    txt += `file 'frames/${quadros[i].nome}'\nduration ${d.toFixed(4)}\n`;
  }
  txt += `file 'frames/${quadros[quadros.length - 1].nome}'\n`;
  fs.writeFileSync(`${OUT}/quadros.txt`, txt);
  fs.writeFileSync(`${OUT}/info.json`, JSON.stringify({ quadros: quadros.length, duracao: tFim - t0, atrasos, erros }));
  console.log(VID, 'quadros', quadros.length, 'dur', (tFim - t0).toFixed(1), 'atrasos', JSON.stringify(atrasos), 'erros', JSON.stringify(erros));
  await browser.close();
})().catch(e => { console.error('FALHOU', e.message); process.exit(1); });

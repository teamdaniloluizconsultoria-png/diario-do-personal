// Renderiza uma página HTML com render(t) em quadros 1080x1920 (25 qps).
// Uso: node quadros.js pagina.html DURACAO_SEGUNDOS PASTA_QUADROS [inicio_quadro fim_quadro]
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
(async () => {
  const [pag, dur, out, ini, fim] = process.argv.slice(2);
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 540, height: 960 }, deviceScaleFactor: 2 });
  await p.goto('file://' + path.resolve(pag)); await p.waitForTimeout(800);
  const N = Math.ceil(Number(dur) * 25); fs.mkdirSync(out, { recursive: true });
  for (let i = Number(ini || 0); i < Number(fim || N); i++) {
    await p.evaluate(t => render(t), i / 25);
    await p.screenshot({ path: path.join(out, 'f' + String(i).padStart(5, '0') + '.jpg'), type: 'jpeg', quality: 92 });
  }
  await b.close(); console.log('quadros', N);
})();

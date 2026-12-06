// Exporta cada slide (#c1, #c2, ...) de uma página HTML em JPEG 1080x1350.
// Uso: node slides.js carrossel.html PASTA_SAIDA
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
(async () => {
  const [pag, out] = process.argv.slice(2);
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 560, height: 900 }, deviceScaleFactor: 2 });
  await p.goto('file://' + path.resolve(pag)); await p.waitForTimeout(600); fs.mkdirSync(out, { recursive: true });
  for (let i = 1; i <= 10; i++) { const el = await p.$('#c' + i); if (!el) break;
    await el.screenshot({ path: path.join(out, 'slide-' + String(i).padStart(2, '0') + '.jpg'), type: 'jpeg', quality: 93 }); console.log('slide', i); }
  await b.close();
})();

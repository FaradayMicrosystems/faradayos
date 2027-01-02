// Paints the FaradayOS Dusk lock screen layers: node render.js OUTDIR   (needs Playwright's Chromium)
const {chromium} = require('playwright'); const fs = require('fs'); const path = require('path');
(async () => {
  const out = path.resolve(process.argv[2] || 'layers'); fs.mkdirSync(out, {recursive: true});
  const b = await chromium.launch(); const p = await b.newPage();
  await p.goto('file://' + path.join(__dirname, 'paint.html'));
  await p.waitForFunction('window.__done', null, {timeout: 120000});
  const o = await p.evaluate(() => window.__out);
  for (const [k, v] of Object.entries(o)) fs.writeFileSync(path.join(out, k), Buffer.from(v.split(',')[1], 'base64'));
  await b.close();
})();

'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require.resolve('../server-patch/app-api'), 'utf8');
const moduleBox = { exports: {} };
const http = {
  sendJSON(res, status, value, headers) { const body = JSON.stringify(value); res.writeHead(status, headers || {}); res.end(body); },
  sendText(res, status, value) { res.writeHead(status, {}); res.end(String(value)); }
};
const sandbox = {
  module: moduleBox, exports: moduleBox.exports,
  require(name) {
    if (name === './http') return http;
    if (name === './customer-api') return { requireLogin() { throw new Error('Public catalog must not require login'); } };
    if (name === 'fs' || name === 'os' || name === 'path' || name === 'child_process') return require(name);
    throw new Error('Unexpected dependency: ' + name);
  },
  console, Buffer, Map, Promise, Number, String, RegExp, Math
};
vm.runInNewContext(source, sandbox, { filename: 'app-api.js' });
const appApi = moduleBox.exports;

async function requestCatalog(products, categories) {
  let status = 0, headers = {}, body = '';
  const res = {
    writeHead(code, h) { status = code; headers = h || {}; },
    end(value) { body = value || ''; }
  };
  const ctx = {
    ip: '127.0.0.1', limiter: { hit() { return { ok: true }; } },
    db: { data: { products, categories } }
  };
  await appApi.handle({ method: 'GET' }, res, new URL('https://vihanpub.ir/app-api/catalog'), ctx);
  return { status, headers, json: JSON.parse(body) };
}

(async () => {
  const result = await requestCatalog([
    { id: 1, t: 'کتاب دیجیتال', a: 'نویسنده', active: true, published: true, digitalEnabled: true, pdfPrice: 89000, pdfFullFile: 'secret.pdf', pdfSampleFile: 'sample.pdf' },
    { id: 2, t: 'کتاب چاپی', active: true, published: true, digitalEnabled: false, printPrice: 50000 },
    { id: 3, t: 'پیش‌نویس دیجیتال', active: true, published: false, digitalEnabled: true, pdfPrice: 1000 },
    { id: 4, t: 'غیرفعال دیجیتال', active: false, published: true, digitalEnabled: true, pdfPrice: 1000 }
  ], [{ key: 'roman', name: 'رمان' }]);

  assert.equal(result.status, 200);
  assert.equal(result.json.products.length, 1);
  assert.equal(result.json.products[0].id, 1);
  assert.equal(result.json.products[0].price, 89000);
  assert.equal(result.json.categories[0].slug, 'roman');
  assert.equal(Object.prototype.hasOwnProperty.call(result.json.products[0], 'pdfFullFile'), false);
  assert.equal(Object.prototype.hasOwnProperty.call(result.json.products[0], 'pdfSampleFile'), false);
  console.log('PASS: public catalog exposes only active, published digital metadata; private PDF paths are excluded.');
})().catch((err) => { console.error(err); process.exit(1); });

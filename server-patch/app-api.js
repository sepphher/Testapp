'use strict';
// واسط اپ ویهان: گنجینه‌ی مشتری، دریافت PDF خریداری‌شده و تصویر صفحه‌های PDF.
// فقط برای مشتری واردشده و فقط برای کتاب‌های خریداری‌شده‌ی خودش.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFile } = require('child_process');
const H = require('./http');
const customerApi = require('./customer-api');

const CACHE_DIR = path.join(os.tmpdir(), 'vihan-page-cache');
const infoCache = new Map();
const pending = new Map();

function fullFileOf(p) {
  return p && p.pdfFullFile && /^[a-f0-9]{32}\.pdf$/.test(p.pdfFullFile) ? p.pdfFullFile : '';
}

function run(cmd, args, timeoutMs) {
  return new Promise((resolve, reject) => {
    execFile(cmd, args, { timeout: timeoutMs || 20000 }, (err, stdout) => (err ? reject(err) : resolve(String(stdout))));
  });
}

async function pageCount(fullPath, st) {
  const key = fullPath + ':' + st.mtimeMs;
  if (infoCache.has(key)) return infoCache.get(key);
  const out = await run('pdfinfo', [fullPath]);
  const m = out.match(/Pages:\s+(\d+)/);
  const pages = m ? Number(m[1]) : 0;
  infoCache.set(key, pages);
  return pages;
}

function renderPage(fullPath, id, mtime, n) {
  fs.mkdirSync(CACHE_DIR, { recursive: true });
  const base = path.join(CACHE_DIR, id + '-' + Math.floor(mtime) + '-' + n);
  const out = base + '.jpg';
  if (fs.existsSync(out)) return Promise.resolve(out);
  if (pending.has(out)) return pending.get(out);
  const job = run('pdftoppm', ['-jpeg', '-jpegopt', 'quality=82', '-r', '110', '-f', String(n), '-l', String(n), '-singlefile', fullPath, base], 30000)
    .then(() => { pending.delete(out); return out; })
    .catch((e) => { pending.delete(out); throw e; });
  pending.set(out, job);
  return job;
}

function ownedBooks(db, cust) {
  return (cust.pdfBooks || [])
    .map((id) => db.data.products.find((p) => p.id === id && fullFileOf(p)))
    .filter(Boolean);
}

async function handle(req, res, url, ctx) {
  if (req.method !== 'GET') return H.sendText(res, 404, 'Not Found');
  const lim = ctx.limiter.hit('page:' + ctx.ip, 240, 60000);
  if (!lim.ok) return H.sendText(res, 429, 'Too Many Requests', 'text/plain', { 'Retry-After': String(lim.retryAfter || 60) });

  // کاتالوگ عمومی فقط فراداده‌ی کتاب‌های دیجیتال منتشرشده را برمی‌گرداند؛
  // هیچ مسیر فایل، نام فایل خصوصی یا اطلاعات مالکیت در پاسخ وجود ندارد.
  if (url.pathname === '/app-api/catalog') {
    const products = (ctx.db.data.products || []).filter((p) =>
      p && p.active && p.published !== false && p.digitalEnabled === true
    ).map((p) => ({
      id: p.id, title: p.t || '', author: p.a || '', description: p.d || '',
      img: p.img || '', category: p.cat || '',
      price: Number(p.pdfPrice || 0), pages: Number(p.pages || 0),
      c1: p.c1 || '#C62828', c2: p.c2 || '#8FCC1A',
      pattern: Number.isInteger(p.p) ? p.p : 0, icon: p.icon || '',
      hasSample: !!p.pdfSampleFile
    }));
    const categories = (ctx.db.data.categories || []).map((c) => ({
      id: c.id || c.slug || c.key || '', name: c.name || c.title || '',
      slug: c.slug || c.id || c.key || ''
    })).filter((c) => c.name && c.slug);
    return H.sendJSON(res, 200, { ok: true, products, categories }, { 'Cache-Control': 'no-store' });
  }

  // تمام مسیرهای مالکیت و فایل همچنان نیازمند نشست معتبر هستند.
  const sess = customerApi.requireLogin(req, ctx.db, false);
  const cust = sess.cust;

  if (url.pathname === '/app-api/library') {
    const full = [];
    for (const p of ownedBooks(ctx.db, cust)) {
      const fullPath = path.join(ctx.bookDir, fullFileOf(p));
      let st;
      try { st = fs.statSync(fullPath); } catch (e) { continue; }
      let pages = 0;
      try { pages = await pageCount(fullPath, st); } catch (e) { pages = 0; }
      full.push({
        id: p.id, title: p.t, author: p.a, img: p.img || '',
        c1: p.c1 || '#C62828', c2: p.c2 || '#8FCC1A',
        p: Number.isInteger(p.p) ? p.p : 0, icon: p.icon || '',
        pages, version: Math.floor(st.mtimeMs)
      });
    }
    return H.sendJSON(res, 200, { ok: true, full });
  }

  // دریافت PDF کامل فقط برای مشتری واردشده و مالک همان کتاب.
  // فایل اصلی از مسیر خصوصی data/books خوانده می‌شود و هیچ URL عمومی برای آن ساخته نمی‌شود.
  const fileMatch = url.pathname.match(/^\/app-api\/file\/(\d+)$/);
  if (fileMatch) {
    const id = Number(fileMatch[1]);
    const p = ownedBooks(ctx.db, cust).find((x) => x.id === id);
    if (!p) return H.sendText(res, 403, 'این کتاب در گنجینه‌ی شما نیست.');
    const filename = fullFileOf(p);
    if (!filename) return H.sendText(res, 404, 'Not Found');
    const fullPath = path.join(ctx.bookDir, filename);
    let st;
    try {
      st = fs.statSync(fullPath);
      if (!st.isFile()) return H.sendText(res, 404, 'Not Found');
    } catch (e) {
      return H.sendText(res, 404, 'Not Found');
    }
    res.writeHead(200, {
      'Content-Type': 'application/pdf',
      'Content-Length': st.size,
      'Content-Disposition': 'attachment; filename="vihan-book-' + id + '.pdf"',
      'Cache-Control': 'private, no-store',
      'X-Content-Type-Options': 'nosniff',
      'Accept-Ranges': 'none'
    });
    const stream = fs.createReadStream(fullPath);
    stream.on('error', () => { if (!res.headersSent) H.sendText(res, 500, 'خطا در خواندن فایل کتاب.'); else res.destroy(); });
    stream.pipe(res);
    return;
  }

  const m = url.pathname.match(/^\/app-api\/page\/(\d+)\/(\d+)\.jpg$/);
  if (m) {
    const id = Number(m[1]);
    const n = Number(m[2]);
    const p = ownedBooks(ctx.db, cust).find((x) => x.id === id);
    if (!p) { return H.sendText(res, 403, 'این کتاب در گنجینه‌ی شما نیست.'); }
    const fullPath = path.join(ctx.bookDir, fullFileOf(p));
    let st;
    try { st = fs.statSync(fullPath); } catch (e) { return H.sendText(res, 404, 'Not Found'); }
    let pages = 0;
    try { pages = await pageCount(fullPath, st); } catch (e) { return H.sendText(res, 500, 'ابزار نمایش PDF روی سرور نصب نیست (pdfinfo).'); }
    if (!(n >= 1 && n <= pages)) { return H.sendText(res, 404, 'Not Found'); }
    let file;
    try { file = await renderPage(fullPath, id, st.mtimeMs, n); }
    catch (e) { return H.sendText(res, 500, 'ابزار تبدیل PDF روی سرور نصب نیست (pdftoppm).'); }
    const buf = fs.readFileSync(file);
    res.writeHead(200, {
      'Content-Type': 'image/jpeg',
      'Content-Length': buf.length,
      'Cache-Control': 'private, max-age=86400',
      'X-Content-Type-Options': 'nosniff',
    });
    res.end(buf);
    for (const k of [n + 1, n + 2]) {
      if (k <= pages) { renderPage(fullPath, id, st.mtimeMs, k).catch(() => {}); }
    }
    return;
  }

  return H.sendText(res, 404, 'Not Found');
}

module.exports = { handle };

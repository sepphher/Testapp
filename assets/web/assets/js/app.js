/* ورود و گنجینه‌ی ویهان در اپ. داده‌ها از طریق پل VihanBridge با Flutter رد و بدل می‌شوند. */
(function () {
  'use strict';

  var FA = '۰۱۲۳۴۵۶۷۸۹';
  var $ = function (id) { return document.getElementById(id); };

  function fa(n) { return String(n).replace(/\d/g, function (d) { return FA[d]; }); }
  function latin(s) { return String(s).replace(/[۰-۹]/g, function (d) { return String(FA.indexOf(d)); }); }
  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function send(obj) {
    if (window.VihanBridge) { window.VihanBridge.postMessage(JSON.stringify(obj)); }
  }
  /* اجرای دوباره‌ی یک انیمیشن CSS */
  function replay(el, cls) {
    el.classList.remove(cls);
    void el.offsetWidth;
    el.classList.add(cls);
  }

  var form = $('login-form');
  var submitBtn = $('login-submit');
  var spinner = $('login-spinner');
  var submitText = $('login-text');
  var viewLogin = $('view-login');
  var viewLibrary = $('view-library');
  var viewStore = $('view-store');
  var catalogProducts = [];
  var activeCategory = '';
  var selectedProduct = null;
  var captchaQ = $('captcha-q');
  var answer = 0;
  var refreshTimer = null;

  function newCaptcha() {
    var a = 1 + Math.floor(Math.random() * 9);
    var b = 1 + Math.floor(Math.random() * 9);
    answer = a + b;
    captchaQ.textContent = fa(a) + ' + ' + fa(b) + ' = ؟';
    $('l-captcha').value = '';
    replay(captchaQ, 'fresh');
  }
  function setError(input, msg) {
    var box = input.parentNode.querySelector('.field-error');
    if (box) { box.textContent = msg || ''; }
  }
  function clearErrors() {
    form.querySelectorAll('.field-error').forEach(function (el) { el.textContent = ''; });
  }
  function setBusy(busy) {
    submitBtn.disabled = busy;
    spinner.hidden = !busy;
    submitText.textContent = busy ? 'در حال ورود' : 'ورود';
  }
  function stopRefresh() {
    if (refreshTimer) { clearInterval(refreshTimer); refreshTimer = null; }
  }
  function showStore() {
    stopRefresh();
    viewLogin.hidden = true; viewLibrary.hidden = true; viewStore.hidden = false;
    replay(viewStore, 'view-enter');
  }
  function showLogin(message) {
    stopRefresh();
    viewStore.hidden = true; viewLibrary.hidden = true;
    viewLogin.hidden = false;
    replay(viewLogin, 'view-enter');
    if (message) { setError($('l-password'), message); }
  }
  function showLibrary() {
    viewLogin.hidden = true; viewStore.hidden = true;
    viewLibrary.hidden = false;
    replay(viewLibrary, 'view-enter');
    send({ action: 'refresh' });
    stopRefresh();
    refreshTimer = setInterval(function () { send({ action: 'refresh' }); }, 30000);
  }

  function renderLibrary(books) {
    var box = $('library-list');
    if (!books || !books.length) {
      box.innerHTML = '<p class="muted">هنوز کتابی در گنجینه‌ی شما نیست.</p>';
      return;
    }
    box.innerHTML = books.map(function (b, i) {
      var cover;
      if (b.cover) {
        cover = '<div class="cover cover-img lib-cover-art" style="--c1:' + esc(b.color) + ';--c2:' + esc(b.color2 || '#8FCC1A') + '">' +
          '<img src="' + esc(b.cover) + '" alt="جلد ' + esc(b.title) + '" loading="lazy" onerror="this.onerror=null;this.style.display=\'none\';this.parentNode.classList.add(\'cover-image-error\');">' +
          '<div class="cover-fallback-content"><span class="cover-pub">انتشارات ویهان</span><strong class="cover-title">' + esc(b.title) + '</strong><span class="cover-author">' + esc(b.author || '') + '</span></div>' +
          '</div>';
      } else {
        var pattern = Math.max(0, Math.min(4, Number(b.pattern) || 0));
        cover = '<div class="cover p' + pattern + ' lib-cover-art" style="--c1:' + esc(b.color || '#C62828') + ';--c2:' + esc(b.color2 || '#8FCC1A') + '">' +
          '<span class="cover-pub">انتشارات ویهان</span>' +
          '<strong class="cover-title">' + esc(b.title) + '</strong>' +
          '<span class="cover-author">' + esc(b.author || '') + '</span></div>';
      }
      return '<article class="lib-item" style="animation-delay:' + (i * 70) + 'ms">' +
        '<div class="lib-cover" data-title="' + esc(b.title) + '" data-author="' + esc(b.author || '') + '">' + cover + '</div>' +
        '<div class="lib-meta"><h3>' + esc(b.title) + '</h3>' +
        '<p class="muted">' + esc(b.author) + ' • ' + fa(b.pages) + ' صفحه</p>' +
        '<div class="lib-actions">' +
        '<button class="btn btn-primary" type="button" data-id="' + Number(b.id) + '">مطالعه</button>' +
        '</div></div>' +
        '</article>';
    }).join('');
    box.querySelectorAll('button[data-id]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        send({ action: 'open', id: Number(btn.getAttribute('data-id')) });
      });
    });
  }

  function money(n) { return fa(Math.max(0, Number(n) || 0).toLocaleString('en-US')) + ' تومان'; }
  function coverHtml(b) {
    var style = '--c1:' + esc(b.c1 || '#C62828') + ';--c2:' + esc(b.c2 || '#4a3032');
    if (b.img) return '<div class="catalog-cover" style="' + style + '"><img loading="lazy" src="' + esc(coverUrl(b.img)) + '" alt="جلد ' + esc(b.title) + '" onerror="this.style.display=\'none\'"></div>';
    return '<div class="catalog-cover cover-generated" style="' + style + '"><small>انتشارات ویهان</small><strong>' + esc(b.title) + '</strong><span>' + esc(b.author || '') + '</span></div>';
  }
  function coverUrl(raw) {
    var v = String(raw || '').trim();
    if (!v) return '';
    if (/^https?:\/\//i.test(v)) return v;
    return 'https://vihanpub.ir/' + v.replace(/^\//, '');
  }
  function renderCatalog() {
    var q = latin($('catalog-search').value || '').trim().toLowerCase();
    var list = catalogProducts.filter(function (b) {
      var match = !q || (String(b.title || '') + ' ' + String(b.author || '')).toLowerCase().indexOf(q) >= 0;
      return match && (!activeCategory || String(b.category || '') === activeCategory);
    });
    $('catalog-count').textContent = fa(list.length) + ' عنوان';
    if (!list.length) { $('catalog-grid').innerHTML = '<div class="catalog-empty">کتابی با این مشخصات پیدا نشد.</div>'; return; }
    $('catalog-grid').innerHTML = list.map(function (b) {
      return '<article class="catalog-card" data-product="' + Number(b.id) + '">' + coverHtml(b) +
        '<div class="catalog-card-body"><h3>' + esc(b.title) + '</h3><p>' + esc(b.author || 'نویسنده ثبت نشده') + '</p>' +
        '<div class="catalog-card-bottom"><strong>' + money(b.price) + '</strong><button type="button" class="btn btn-ghost btn-sm" data-detail="' + Number(b.id) + '">جزئیات</button></div></div></article>';
    }).join('');
    $('catalog-grid').querySelectorAll('[data-detail]').forEach(function (btn) {
      btn.addEventListener('click', function () { showProduct(Number(btn.getAttribute('data-detail'))); });
    });
  }
  function renderCategories(categories) {
    var all = '<button type="button" class="category-chip active" data-category="">همه کتاب‌ها</button>';
    var known = {};
    categories.forEach(function (c) {
      if (!c || !c.slug || !c.name || known[c.slug]) return;
      known[c.slug] = true;
      all += '<button type="button" class="category-chip" data-category="' + esc(c.slug) + '">' + esc(c.name) + '</button>';
    });
    $('catalog-categories').innerHTML = all;
    $('catalog-categories').querySelectorAll('button').forEach(function (btn) {
      btn.addEventListener('click', function () {
        activeCategory = btn.getAttribute('data-category') || '';
        $('catalog-categories').querySelectorAll('button').forEach(function (x) { x.classList.toggle('active', x === btn); });
        renderCatalog();
      });
    });
  }
  function showProduct(id) {
    selectedProduct = catalogProducts.find(function (b) { return Number(b.id) === id; });
    if (!selectedProduct) return;
    var b = selectedProduct;
    var old = $('product-detail');
    if (old) old.remove();
    var modal = document.createElement('section'); modal.id = 'product-detail'; modal.className = 'product-detail';
    modal.innerHTML = '<div class="product-detail-panel"><button class="detail-close" type="button" aria-label="بستن">×</button>' +
      coverHtml(b) + '<div class="product-detail-copy"><span class="eyebrow">نسخه دیجیتال ویهان</span><h2>' + esc(b.title) + '</h2><p class="detail-author">' + esc(b.author || 'نویسنده ثبت نشده') + '</p>' +
      '<p class="detail-description">' + esc(b.description || 'توضیحات تکمیلی این کتاب هنوز ثبت نشده است.') + '</p>' +
      '<div class="detail-facts"><span>تعداد صفحات: ' + fa(b.pages || '—') + '</span><strong>' + money(b.price) + '</strong></div>' +
      '<button class="btn btn-primary btn-block" type="button" id="detail-login">ورود برای بررسی دسترسی</button></div></div>';
    document.body.appendChild(modal);
    modal.querySelector('.detail-close').addEventListener('click', function () { modal.remove(); });
    modal.addEventListener('click', function (e) { if (e.target === modal) modal.remove(); });
    $('detail-login').addEventListener('click', function () { modal.remove(); showLogin(); });
  }
  $('catalog-search').addEventListener('input', renderCatalog);
  $('open-login').addEventListener('click', function () { showLogin(); });
  $('login-back').addEventListener('click', showStore);
  $('open-library').addEventListener('click', function () { if (window.VihanApp && window.VihanApp.hasSession) showLibrary(); else showLogin(); });
  $('back-store').addEventListener('click', showStore);

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    clearErrors();
    var mobileInput = $('l-mobile');
    var passInput = $('l-password');
    var capInput = $('l-captcha');
    var mobile = latin(mobileInput.value.trim());

    if (!/^09\d{9}$/.test(mobile)) { setError(mobileInput, 'شماره موبایل معتبر نیست'); return; }
    if (!passInput.value) { setError(passInput, 'رمز عبور را وارد کنید'); return; }
    if (Number(latin(capInput.value.trim())) !== answer) {
      setError(capInput, 'جواب کد امنیتی درست نیست');
      newCaptcha();
      return;
    }
    setBusy(true);
    send({ action: 'login', mobile: mobile, password: passInput.value });
  });

  $('logout').addEventListener('click', function () {
    window.VihanApp.hasSession = false;
    send({ action: 'logout' });
    form.reset();
    clearErrors();
    setBusy(false);
    newCaptcha();
    showStore();
  });

  window.VihanApp = {
    loginResult: function (ok, message) {
      setBusy(false);
      if (ok) { window.VihanApp.hasSession = true; showLibrary(); return; }
      setError($('l-password'), message || 'ورود انجام نشد');
      newCaptcha();
    },
    setLibrary: renderLibrary,
    setCatalog: function (data) { catalogProducts = Array.isArray(data.products) ? data.products : []; renderCategories(Array.isArray(data.categories) ? data.categories : []); renderCatalog(); },
    catalogError: function (message) { $('catalog-grid').innerHTML = '<div class="catalog-empty">' + esc(message || 'دریافت فروشگاه ناموفق بود.') + ' <button class="btn btn-ghost btn-sm" type="button" id="retry-catalog">تلاش دوباره</button></div>'; $('retry-catalog').addEventListener('click', function () { send({ action: 'catalog' }); }); },
    hasSession: false,
    autoLogin: function (books) {
      window.VihanApp.hasSession = true;
      renderLibrary(books);
      showLibrary();
    },
    sessionExpired: function (message) {
      window.VihanApp.hasSession = false;
      setBusy(false);
      showLogin(message);
      newCaptcha();
    },
  };

  newCaptcha();
  showStore();
})();

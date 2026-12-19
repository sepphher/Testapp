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
  function showLogin(message) {
    stopRefresh();
    viewLibrary.hidden = true;
    viewLogin.hidden = false;
    replay(viewLogin, 'view-enter');
    if (message) { setError($('l-password'), message); }
  }
  function showLibrary() {
    viewLogin.hidden = true;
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
    send({ action: 'logout' });
    form.reset();
    clearErrors();
    setBusy(false);
    newCaptcha();
    showLogin();
  });

  window.VihanApp = {
    loginResult: function (ok, message) {
      setBusy(false);
      if (ok) { showLibrary(); return; }
      setError($('l-password'), message || 'ورود انجام نشد');
      newCaptcha();
    },
    setLibrary: renderLibrary,
    autoLogin: function (books) {
      renderLibrary(books);
      showLibrary();
    },
    sessionExpired: function (message) {
      setBusy(false);
      showLogin(message);
      newCaptcha();
    },
  };

  newCaptcha();
  showLogin();
})();

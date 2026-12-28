// English stays in the page itself; the Amharic sits beside it in data-am.
(function () {
  var root = document.documentElement;
  var words = document.querySelectorAll('[data-am]');
  words.forEach(function (e) { e.dataset.en = e.textContent; });
  var title = document.title;

  // The phone: tap a tab in the picture or in the list, and the screen follows.
  var LINKS = { c: 'https://13-140-131-249.sslip.io/', p: 'https://13-140-131-249.sslip.io/pro/' };
  var shown = 'c1';
  var picture = document.getElementById('screen');
  var open = document.getElementById('open-app');
  open.dataset.enC = open.dataset.en;
  open.dataset.amC = open.dataset.am;
  picture.addEventListener('load', function () { picture.style.opacity = ''; });
  // Once the phone is near, fetch the other screens of the same app.
  function fetchRest() {
    for (var i = 1; i < 6; i++) new Image().src = 'app/' + shown[0] + i + '-' + (root.lang === 'am' ? 'am' : 'en') + '.webp';
  }
  var near = false;
  if (window.IntersectionObserver) {
    var watch = new IntersectionObserver(function (seen) {
      if (!seen[0].isIntersecting) return;
      watch.disconnect();
      near = true;
      fetchRest();
    });
    watch.observe(picture);
  }
  function show(id) {
    var app = id[0], am = root.lang === 'am';
    shown = id;
    var file = 'app/' + id + '-' + (am ? 'am' : 'en') + '.webp';
    if (picture.getAttribute('src') !== file) {
      // Never leave the last screen under a new name while this one loads.
      picture.style.opacity = '0';
      picture.src = file;
    }
    document.querySelectorAll('[data-screen]').forEach(function (b) {
      var on = b.dataset.screen === id;
      b.setAttribute('aria-pressed', String(on));
      if (on) picture.alt = (am ? (app === 'c' ? 'አኪሊል፦ ' : 'አኪሊል ፕሮ፦ ') : (app === 'c' ? 'Akilil: ' : 'Akilil Pro: ')) + b.querySelector('b').textContent;
    });
    document.querySelectorAll('[data-app]').forEach(function (b) { b.setAttribute('aria-pressed', String(b.dataset.app === app)); });
    document.querySelectorAll('[data-for]').forEach(function (t) { t.hidden = t.dataset.for !== app; });
    open.href = LINKS[app];
    open.dataset.en = app === 'c' ? open.dataset.enC : 'Open Akilil Pro';
    open.dataset.am = app === 'c' ? open.dataset.amC : 'አኪሊል ፕሮን ይክፈቱ';
    open.textContent = am ? open.dataset.am : open.dataset.en;
    if (near) fetchRest();
  }
  document.querySelectorAll('[data-screen]').forEach(function (b) { b.addEventListener('click', function () { show(b.dataset.screen); }); });
  document.querySelectorAll('[data-app]').forEach(function (b) { b.addEventListener('click', function () { show(b.dataset.app + '1'); }); });
  document.querySelectorAll('.dock i').forEach(function (spot, i) { spot.addEventListener('click', function () { show(shown[0] + (i + 1)); }); });

  function speak(lang, keep) {
    var am = lang === 'am';
    root.lang = lang;
    words.forEach(function (e) { e.textContent = am ? e.dataset.am : e.dataset.en; });
    [['alt', 'amAlt'], ['aria-label', 'amLabel']].forEach(function (pair) {
      document.querySelectorAll(pair[1] === 'amAlt' ? '[data-am-alt]' : '[data-am-label]').forEach(function (e) {
        if (!e.dataset.enWas) e.dataset.enWas = e.getAttribute(pair[0]);
        e.setAttribute(pair[0], am ? e.dataset[pair[1]] : e.dataset.enWas);
      });
    });
    show(shown);
    document.title = am ? 'አኪሊል፦ በእውነት የሚረዳዎትን ሰው ያናግሩ' : title;
    document.querySelectorAll('[data-lang]').forEach(function (b) { b.setAttribute('aria-pressed', String(b.dataset.lang === lang)); });
    if (keep) try { localStorage.setItem('akilil-lang', lang); } catch (_) {}
  }
  document.querySelectorAll('[data-lang]').forEach(function (b) {
    b.addEventListener('click', function () { speak(b.dataset.lang, true); });
  });
  var saved;
  try { saved = localStorage.getItem('akilil-lang'); } catch (_) {}
  if (saved === 'am' || (!saved && /^am\b/.test(navigator.language || ''))) speak('am');
})();

// English stays in the page itself; the Amharic sits beside it in data-am.
(function () {
  var root = document.documentElement;
  var words = document.querySelectorAll('[data-am]');
  words.forEach(function (e) { e.dataset.en = e.textContent; });
  var title = document.title;

  // The phone: tap a tab in the picture or in the list, and the screen follows.
  var LINKS = { c: 'https://13-140-131-249.sslip.io/', p: 'https://13-140-131-249.sslip.io/pro/' };
  var shown = 'c2';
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
  // Pictures further down wait until someone is close, so the film gets a slow line to itself.
  function fill(e) { if (e.dataset.src) { e.src = e.dataset.src; e.removeAttribute('data-src'); } }
  var waiting = document.querySelectorAll('img[data-src]');
  if (!window.IntersectionObserver) waiting.forEach(fill);
  else {
    var close = new IntersectionObserver(function (seen) {
      seen.forEach(function (s) { if (s.isIntersecting) { close.unobserve(s.target); fill(s.target); } });
    }, { rootMargin: '500px' });
    waiting.forEach(function (e) { close.observe(e); });
  }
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
    if (picture.dataset.src) picture.dataset.src = file;
    else if (picture.getAttribute('src') !== file) {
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

  // The film: five short scenes. The first streams at once; each next one loads while the last plays.
  var still = window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches;
  var box = document.getElementById('film'), pause = document.getElementById('pause');
  var SCENES = ['1-sunrise', '4-coffee', '2-friends', '3-lake', '5-akilil'];
  // Slow lines still get the film, in a lighter version.
  var slow = navigator.connection && (navigator.connection.saveData || /2g|3g/.test(navigator.connection.effectiveType || ''));
  var size = window.matchMedia && matchMedia('(max-width: 760px)').matches ? '-tall' : slow ? '-lite' : '';
  var clips = [], loaded = [], now = 0, layer = 1, halted = still, changing = false;
  function play(v) { var p = v.play(); if (p) p.catch(function () {}); }
  function named() {
    var am = root.lang === 'am';
    pause.classList.toggle('playing', !halted);
    pause.setAttribute('aria-label', halted ? (am ? 'ፊልሙን ያጫውቱ' : 'Play the film') : (am ? 'ፊልሙን ያቁሙ' : 'Pause the film'));
  }
  function next() {
    var v = clips[now], to = (now + 1) % SCENES.length;
    if (halted || changing || !loaded[to] || !v.duration || v.duration - v.currentTime > .95) return;
    changing = true;
    var w = clips[to];
    w.currentTime = 0;
    w.style.zIndex = ++layer;
    play(w);
    w.classList.add('on');
    now = to;
    setTimeout(function () { v.pause(); v.classList.remove('on'); changing = false; }, 1000);
  }
  function follow(v, i) {
    v.muted = true;
    v.addEventListener('timeupdate', next);
    v.addEventListener('ended', next);
    function done() {
      if (loaded[i]) return;
      loaded[i] = true;
      if (i + 1 < SCENES.length) fetchScene(i + 1);
      next();
    }
    if (v.readyState > 3) done(); else v.addEventListener('canplaythrough', done);
  }
  function fetchScene(i) {
    var v = document.createElement('video'), src = 'film/' + SCENES[i] + size + '.mp4';
    v.muted = v.playsInline = true;
    v.setAttribute('muted', '');
    v.setAttribute('playsinline', '');
    v.tabIndex = -1;
    v.preload = 'auto';
    clips[i] = v;
    follow(v, i);
    box.appendChild(v);
    if (!i) { v.src = src; return; }
    // Whole scene first, so it never stops halfway on a slow line.
    fetch(src).then(function (r) { if (!r.ok) throw 0; return r.blob(); })
      .then(function (b) { v.src = URL.createObjectURL(b); }, function () { v.src = src; });
  }
  fetchScene(0);
  clips[0].addEventListener('playing', function () { clips[0].classList.add('on'); });
  if (!still) play(clips[0]);
  // Some phones refuse to start a film until the first touch.
  ['pointerdown', 'scroll', 'keydown'].forEach(function (e) {
    addEventListener(e, function () { if (!halted && clips[now].paused && !clips[now].ended) play(clips[now]); }, { once: true, passive: true });
  });
  pause.addEventListener('click', function () {
    halted = !halted;
    if (halted) clips[now].pause(); else if (clips[now].ended) next(); else play(clips[now]);
    named();
  });
  pause.hidden = false;
  named();

  // Let it go: the words lift off the page like steam. They are never stored or sent.
  var page = document.getElementById('page'), mind = document.getElementById('mind');
  var rising = page.querySelector('.rising'), gone = document.getElementById('gone'), left = false;
  function say() { gone.textContent = gone.getAttribute((root.lang === 'am' ? 'data-am-' : 'data-') + (left ? 'end' : 'start')); }
  mind.addEventListener('input', function () { if (left) { left = false; say(); } });
  page.addEventListener('submit', function (e) {
    e.preventDefault();
    var text = mind.value;
    if (!text.trim()) { mind.focus(); return; }
    mind.value = '';
    left = true;
    say();
    if (still || !rising.animate) return;
    var old = document.createElement('div'), n = 0;
    old.style.marginTop = -mind.scrollTop + 'px';
    text.split(/(\s+)/).forEach(function (word) {
      if (!word.trim()) { old.appendChild(document.createTextNode(word)); return; }
      var w = document.createElement('span');
      Array.from(word).forEach(function (letter) {
        var s = document.createElement('i');
        s.textContent = letter;
        w.appendChild(s);
        var drift = Math.sin(n / 5) * 26 + (Math.random() - .5) * 30;
        s.animate([
          { transform: 'none', opacity: 1, filter: 'blur(0)' },
          { transform: 'translate(' + drift * .3 + 'px,-34px) rotate(' + drift * .3 + 'deg)', opacity: .75, filter: 'blur(1px)', offset: .4 },
          { transform: 'translate(' + drift + 'px,-150px) rotate(' + drift + 'deg) scale(1.5)', opacity: 0, filter: 'blur(9px)' }
        ], { duration: 2600 + Math.random() * 900, delay: Math.min(n * 14, 1600) + Math.random() * 250, easing: 'cubic-bezier(.35,0,.6,1)', fill: 'both' });
        n++;
      });
      old.appendChild(w);
    });
    rising.appendChild(old);
    page.classList.add('leaving');
    setTimeout(function () { old.remove(); if (!rising.firstChild) page.classList.remove('leaving'); }, 5000);
  });

  function speak(lang, keep) {
    var am = lang === 'am';
    root.lang = lang;
    words.forEach(function (e) { e.textContent = am ? e.dataset.am : e.dataset.en; });
    ['alt', 'label', 'placeholder'].forEach(function (kind) {
      var attr = kind === 'label' ? 'aria-label' : kind;
      document.querySelectorAll('[data-am-' + kind + ']').forEach(function (e) {
        var was = 'data-en-' + kind;
        if (!e.hasAttribute(was)) e.setAttribute(was, e.getAttribute(attr));
        e.setAttribute(attr, e.getAttribute((am ? 'data-am-' : 'data-en-') + kind));
      });
    });
    show(shown);
    named();
    document.title = am ? 'አኪሊል፦ ከባለሙያዎችና ከአማካሪዎች ጋር የግል ቆይታ' : title;
    say();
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

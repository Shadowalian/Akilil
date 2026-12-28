// English stays in the page itself; the Amharic sits beside it in data-am.
(function () {
  var root = document.documentElement;
  var words = document.querySelectorAll('[data-am]');
  words.forEach(function (e) { e.dataset.en = e.textContent; });
  var title = document.title;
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

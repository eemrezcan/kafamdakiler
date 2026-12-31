// Habit pages: the form, the habit list's quick entries and order, and the charts.

(function () {
  // <div data-kd-when="Input.Siklik=BelirliGunler"> is shown only while that field has that value; its fields are disabled otherwise, so they
  // are not posted. <fieldset data-kd-gizle="Input.Tur=Raf|Input.Olcu=EvetHayir"> is hidden while one of these holds and checks its
  // data-kd-zorla radio instead: the value is still posted.
  function valueOf(name) {
    var field = document.querySelector(
      'input[name="' + name + '"]:checked, input[type="hidden"][name="' + name + '"], select[name="' + name + '"]');
    return field ? field.value : '';
  }

  function holds(rule) {
    var pair = rule.split('=');
    return valueOf(pair[0]) === pair[1];
  }

  function apply() {
    document.querySelectorAll('[data-kd-gizle]').forEach(function (section) {
      var hide = section.getAttribute('data-kd-gizle').split('|').some(holds);
      section.hidden = hide;
      var forced = hide && section.querySelector('[data-kd-zorla]:not([data-kd-zorla=""])');
      if (forced) forced.checked = true;
    });
    document.querySelectorAll('[data-kd-when]').forEach(function (section) {
      var show = holds(section.getAttribute('data-kd-when'));
      section.hidden = !show;
      section.querySelectorAll('input, select, textarea').forEach(function (field) {
        field.disabled = !show;
      });
    });
  }

  document.addEventListener('change', apply);
  apply();
  window.kdKosullar = apply;
})();

// The habit form: a new habit starts with the suggestions of its type, and in a window it is sent without leaving the page.
(function () {
  var ONERI = {
    Sayac: { Ikon: 'glass-water', Renk: 'blue', GunlukHedef: '8', Birim: 'bardak' },
    Raf: { Ikon: 'book-open', Renk: 'violet', GunlukHedef: '30', Birim: 'sayfa' }
  };

  // Changing the type swaps the suggestions that were left as they were.
  document.addEventListener('change', function (e) {
    var form = e.target.closest && e.target.closest('form[data-kd-yeni]');
    if (!form || e.target.name !== 'Input.Tur') return;
    var yeni = ONERI[e.target.value], eski = ONERI[e.target.value === 'Raf' ? 'Sayac' : 'Raf'];
    Object.keys(yeni).forEach(function (ad) {
      var alanlar = form.querySelectorAll('[name="Input.' + ad + '"]');
      if (alanlar.length === 1) {
        if (alanlar[0].value === eski[ad]) alanlar[0].value = yeni[ad];
        return;
      }
      var secili = form.querySelector('[name="Input.' + ad + '"]:checked');
      if (secili && secili.value !== eski[ad]) return;
      alanlar.forEach(function (a) { a.checked = a.value === yeni[ad]; });
    });
  });

  var pencere = document.getElementById('aliskanlik-penceresi');
  if (!pencere) return;
  pencere.addEventListener('shown.bs.modal', function () { pencere.querySelector('[name="Input.Ad"]').focus(); });
  // On its own page "Vazgeç" is a plain link to the list; in the window it only closes the window.
  pencere.addEventListener('click', function (e) {
    if (!e.target.closest('[data-kd-vazgec]')) return;
    e.preventDefault();
    window.bootstrap.Modal.getOrCreateInstance(pencere).hide();
  });

  pencere.addEventListener('submit', function (e) {
    var form = e.target;
    // defaultPrevented: the field checks already refused it.
    if (e.defaultPrevented) return;
    e.preventDefault();
    var dugme = form.querySelector('[type="submit"]');
    if (dugme.disabled) return;
    dugme.disabled = true;
    fetch(form.action, { method: 'POST', headers: { 'X-Kd-Yerinde': '1' }, body: new URLSearchParams(new FormData(form)) })
      .then(function (yanit) {
        if (!yanit.ok) throw new Error(String(yanit.status));
        if ((yanit.headers.get('content-type') || '').indexOf('json') >= 0) {
          return yanit.json().then(function (sonuc) {
            var hedef = new URL(sonuc.git, window.location.href);
            if (hedef.pathname === window.location.pathname && hedef.search === window.location.search) {
              window.location.hash = hedef.hash;
              window.location.reload();
            } else {
              window.location.assign(hedef);
            }
          });
        }
        // Refused: the server sends the form again with what was typed and what is wrong.
        return yanit.text().then(function (html) {
          var yeni = new DOMParser().parseFromString(html, 'text/html').getElementById('kd-aliskanlik-formu');
          if (!yeni) throw new Error('no form');
          yeni = document.importNode(yeni, true);
          form.replaceWith(yeni);
          window.kdKosullar();
          if (window.jQuery && window.jQuery.validator) window.jQuery.validator.unobtrusive.parse(yeni);
          var hatali = yeni.querySelector('.input-validation-error') || yeni.querySelector('[name="Input.Ad"]');
          hatali.focus();
          hatali.scrollIntoView({ block: 'nearest' });
        });
      })
      .catch(function () {
        dugme.disabled = false;
        window.kdBildir('Kaydedilemedi; bağlantıyı kontrol et.', true);
      });
  });
})();

// The habit list and the strip of Bugün: quick entries (and on the list reordering) without loading the page again. Needs gun.js (messages, dragging, bringing the page up to date).
(function () {
  if (!document.querySelector('#kd-aliskanlik-icerik, #kd-bugun-aliskanlik')) return;

  // One request at a time, in the order of the taps: the counter adds to what the server holds, so two at once would lose one.
  var kuyruk = Promise.resolve(), bekleyen = 0, degisti = false;
  function sirada(is) {
    bekleyen++;
    kuyruk = kuyruk.then(is).catch(function () { }).then(function () {
      if (--bekleyen === 0 && degisti) {
        degisti = false;
        window.kdGunYenile();
      }
    });
  }

  // Resolves to the server's {tamam, mesaj}; anything else (no network, an error page, the sign-in page) rejects.
  function gonder(adres, govde, basliklar) {
    return fetch(adres, { method: 'POST', headers: basliklar, body: govde, signal: AbortSignal.timeout(15000) }).then(function (yanit) {
      if (!yanit.ok) throw new Error(String(yanit.status));
      return yanit.json();
    });
  }

  document.addEventListener('submit', function (e) {
    var form = e.target.closest('form[data-kd-yerinde]');
    if (!form || e.defaultPrevented) return;
    e.preventDefault();
    var pencere = form.closest('.modal');
    var dugme = pencere && form.querySelector('[type="submit"]');
    if (dugme && dugme.disabled) return;
    if (dugme) dugme.disabled = true;
    var veri = new URLSearchParams(new FormData(form));
    var girdi = form.querySelector('input[name="miktar"]');
    var yazilan = girdi && girdi.value;

    sirada(function () {
      return gonder(form.getAttribute('action'), veri, { 'X-Kd-Yerinde': '1' }).then(function (sonuc) {
        if (dugme) dugme.disabled = false;
        window.kdBildir(sonuc.mesaj || (sonuc.tamam ? 'Kaydedildi' : 'Kaydedilemedi.'), !sonuc.tamam);
        if (!sonuc.tamam) {
          if (girdi) girdi.value = girdi.defaultValue;
          return;
        }
        degisti = true;
        if (girdi) girdi.defaultValue = yazilan;
        if (pencere) {
          form.reset();
          window.bootstrap.Modal.getOrCreateInstance(pencere).hide();
        }
      }).catch(function () {
        if (dugme) dugme.disabled = false;
        if (girdi) girdi.value = girdi.defaultValue;
        window.kdBildir('Kaydedilemedi; bağlantıyı kontrol et.', true);
      });
    });
  });

  // Reordering: a card moves only inside its own section. A failed save puts the cards back.
  function kartlar(liste) {
    return Array.prototype.slice.call(liste.querySelectorAll(':scope > .kd-habit'));
  }

  function kaydet(liste, onceki) {
    var idler = kartlar(liste).map(function (k) { return k.dataset.kdId; });
    var belirtec = document.querySelector('input[name="__RequestVerificationToken"]').value;
    sirada(function () {
      return gonder(window.location.pathname + '?handler=Sira', JSON.stringify({ kimlikler: idler }),
        { 'Content-Type': 'application/json', 'RequestVerificationToken': belirtec }).then(function (sonuc) {
        window.kdBildir(sonuc.mesaj, !sonuc.tamam);
        if (!sonuc.tamam) onceki.forEach(function (k) { liste.appendChild(k); });
      }).catch(function () {
        onceki.forEach(function (k) { liste.appendChild(k); });
        window.kdBildir('Sıra kaydedilemedi; bağlantıyı kontrol et.', true);
      });
    });
  }

  function kur(kok) {
    window.kdBul(kok, '[data-kd-kartlar]').forEach(function (liste) {
      var onceki;
      kartlar(liste).forEach(function (k) { k.setAttribute('aria-describedby', 'kd-sira-ipucu'); });
      window.kdSurukle(liste, {
        draggable: '.kd-habit',
        filter: 'button, input, select, textarea, label',
        onStart: function () { onceki = kartlar(liste); },
        onEnd: function (e) { if (e.oldIndex !== e.newIndex) kaydet(liste, onceki); }
      });
      liste.addEventListener('keydown', function (e) {
        if (!e.altKey || (e.key !== 'ArrowUp' && e.key !== 'ArrowDown')) return;
        var kart = e.target.closest('.kd-habit');
        if (!kart) return;
        e.preventDefault();
        var hepsi = kartlar(liste), yer = hepsi.indexOf(kart), yeni = yer + (e.key === 'ArrowUp' ? -1 : 1);
        if (yeni < 0 || yeni >= hepsi.length) return;
        var odak = e.target;
        liste.insertBefore(kart, e.key === 'ArrowUp' ? hepsi[yeni] : hepsi[yeni].nextSibling);
        odak.focus();
        kaydet(liste, hepsi);
      });
    });
  }
  // gun.js has already set the page up; the fresh copies it brings in later come through the list of setups.
  window.kdGunKurucular.push(kur);
  kur(document);
})();

// Charts: window.kdCharts.draw(canvasId, config) builds the chart with the theme colors
// and rebuilds it when the light/dark mode changes.
window.kdCharts = (function () {
  var charts = [];

  function css(name, el) {
    return getComputedStyle(el || document.documentElement).getPropertyValue(name).trim();
  }

  // hue: the habit color of the panel around the canvas (kd-c-*), violet when there is none.
  function theme(canvas) {
    var hue = css('--kd-hue', canvas) || css('--kd-violet');
    return { text: css('--kd-text-muted'), line: css('--kd-line'), accent: css('--kd-violet'), pink: css('--kd-pink'),
             hue: hue, hueSoft: hue.length === 7 ? hue + '99' : hue };
  }

  function draw(canvasId, build) {
    var canvas = document.getElementById(canvasId);
    if (!canvas || typeof Chart === 'undefined') return;
    var entry = { canvas: canvas, build: build, chart: null };
    charts.push(entry);
    render(entry);
  }

  function render(entry) {
    if (entry.chart) entry.chart.destroy();
    var colors = theme(entry.canvas);
    var config = entry.build(colors);
    config.options = config.options || {};
    config.options.maintainAspectRatio = false;
    config.options.color = colors.text;
    entry.chart = new Chart(entry.canvas, config);
  }

  new MutationObserver(function () { charts.forEach(render); })
    .observe(document.documentElement, { attributes: true, attributeFilter: ['data-bs-theme'] });

  return { draw: draw };
})();

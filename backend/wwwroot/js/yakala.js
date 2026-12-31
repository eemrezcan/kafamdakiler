// The capture screen and the suggestions (K-0047, K-0044). Everything works without this file: it adds the keyboard shortcut, the photo
// preview, the draft that survives a dropped session, the memory of what was open and the refresh while Claude reads.
(function () {
  var ANAHTAR = 'kd-yakala-acik';
  var acik;
  try {
    acik = new Set(JSON.parse(sessionStorage.getItem(ANAHTAR) || '[]'));
  } catch (e) {
    acik = new Set();
  }

  // Opens again what was open: after a write, a reload, or the list being replaced.
  function acikKalanlar() {
    document.querySelectorAll('details[data-kd-acik]').forEach(function (d) {
      var k = d.getAttribute('data-kd-acik');
      if (d.open) acik.add(k);
      else if (acik.has(k)) d.open = true;
    });
  }

  acikKalanlar();
  document.addEventListener('kd-tazelendi', acikKalanlar);
  // "toggle" does not bubble; it is caught on the way down.
  document.addEventListener('toggle', function (olay) {
    var d = olay.target;
    var k = d.getAttribute && d.getAttribute('data-kd-acik');
    if (!k) return;
    if (d.open) acik.add(k);
    else acik.delete(k);
    try {
      sessionStorage.setItem(ANAHTAR, JSON.stringify(Array.from(acik)));
    } catch (e) { /* a full or closed store only loses the memory of what was open */ }
  }, true);

  // A second press while the first is on its way would answer for the first ("already decided"): a form is sent once.
  document.addEventListener('submit', function (olay) {
    var form = olay.target;
    if (olay.defaultPrevented) return;
    if (form.hasAttribute('data-kd-gonderildi')) olay.preventDefault();
    else form.setAttribute('data-kd-gonderildi', '');
  });
  // Coming back with the browser's "back" brings the page as it was left.
  window.addEventListener('pageshow', function () {
    document.querySelectorAll('[data-kd-gonderildi]').forEach(function (f) { f.removeAttribute('data-kd-gonderildi'); });
  });

  // Ctrl+Enter (Cmd+Enter) in a text box sends its form.
  document.addEventListener('keydown', function (olay) {
    if (olay.key !== 'Enter' || !(olay.ctrlKey || olay.metaKey) || olay.target.tagName !== 'TEXTAREA') return;
    olay.preventDefault();
    olay.target.form.requestSubmit();
  });
})();

// The box.
(function () {
  var form = document.querySelector('[data-kd-kutu]');
  if (!form) return;

  var TASLAK = 'kd-yakala-taslak';
  var metin = form.querySelector('[name="metin"]');
  var claude = form.querySelector('[name="claudeBaksin"]');
  var foto = form.querySelector('[name="foto"]');
  var onizleme = form.querySelector('[data-kd-onizleme]');
  var hata = form.querySelector('[data-kd-kutu-hata]');
  var kaydet = form.querySelector('.kd-kaydet');
  var EN_BUYUK = 10 * 1024 * 1024;
  var adres = null;

  // What was typed survives a session that ran out: it comes back after signing in again, and goes once it is saved.
  try {
    if (form.querySelector('[data-kd-kaydedildi]')) {
      sessionStorage.removeItem(TASLAK);
    } else if (!metin.value) {
      var t = JSON.parse(sessionStorage.getItem(TASLAK) || 'null');
      if (t && t.metin) {
        metin.value = t.metin;
        claude.checked = t.claude;
      }
    }
  } catch (e) { /* no draft */ }

  function taslak() {
    try {
      if (metin.value) sessionStorage.setItem(TASLAK, JSON.stringify({ metin: metin.value, claude: claude.checked }));
      else sessionStorage.removeItem(TASLAK);
    } catch (e) { /* no draft */ }
  }

  metin.addEventListener('input', taslak);
  claude.addEventListener('change', taslak);
  // The cursor goes after what is already there.
  if (document.activeElement === metin) metin.setSelectionRange(metin.value.length, metin.value.length);

  function fotografiGoster() {
    if (adres) URL.revokeObjectURL(adres);
    adres = null;
    var dosya = foto.files[0];
    if (dosya && dosya.size > EN_BUYUK) {
      foto.value = '';
      dosya = null;
      hata.textContent = 'Fotoğraf en çok 10 MB olabilir.';
    } else if (dosya) {
      hata.textContent = '';
    }
    onizleme.hidden = !dosya;
    if (dosya) {
      adres = URL.createObjectURL(dosya);
      onizleme.querySelector('img').src = adres;
    }
  }

  form.classList.add('is-betikli');
  foto.addEventListener('change', fotografiGoster);
  form.querySelector('[data-kd-foto-kaldir]').addEventListener('click', function () {
    foto.value = '';
    fotografiGoster();
    metin.focus();
  });

  form.addEventListener('submit', function (olay) {
    if (!metin.value.trim() && !foto.files.length) {
      olay.preventDefault();
      hata.textContent = 'Yazı ya da fotoğraf ekle.';
      metin.focus();
      return;
    }
    // Set after this event: a disabled button would not submit.
    setTimeout(function () { kaydet.disabled = true; }, 0);
  });
  window.addEventListener('pageshow', function () {
    kaydet.disabled = false;
    fotografiGoster();
  });
})();

// While a capture says "Claude okuyor", the list is fetched again now and then. The box is outside it; a list that is being worked in
// (a field or a control reached with the keyboard, an open edit or question) is left alone until the next turn.
(function () {
  var liste = document.querySelector('[data-kd-liste]');
  if (!liste) return;

  var ARALIK = 8000;

  function mesgul() {
    return liste.querySelector(':focus-visible') !== null
      || liste.querySelector('.kd-duzenle[open], .kd-oneri-duzelt[open], [popover]:popover-open') !== null;
  }

  function sonra() {
    if (liste.querySelector('[data-kd-okunuyor]')) setTimeout(tazele, ARALIK);
  }

  function tazele() {
    if (document.visibilityState !== 'visible' || mesgul()) return sonra();
    fetch(liste.getAttribute('data-kd-liste-adresi'))
      .then(function (yanit) {
        // Signed out: the sign-in page must not end up inside the list. The next action leads to it.
        if (yanit.redirected || !yanit.ok) return null;
        return yanit.text();
      })
      .then(function (html) {
        if (html === null) return;
        if (!mesgul()) {
          liste.innerHTML = html;
          liste.dispatchEvent(new CustomEvent('kd-tazelendi', { bubbles: true }));
        }
        sonra();
      })
      .catch(sonra);
  }

  sonra();
})();

// Bugün and Takvim: the reminder fields of a form. The weekly days show only while the repeat is "Her hafta", and the fields show only
// while the reminder switch is on. Without JavaScript everything stays visible and the server ignores what
// does not apply (days for another repeat, the fields of an unticked reminder).
window.kdGunKurucular = [];

// The elements of `kok` that match, `kok` itself included.
window.kdBul = function (kok, secici) {
  var bulunan = Array.prototype.slice.call(kok.querySelectorAll(secici));
  if (kok.matches && kok.matches(secici)) bulunan.unshift(kok);
  return bulunan;
};

(function () {
  var bul = window.kdBul;
  function gunleriGuncelle(kutu) {
    var tekrar = kutu.querySelector('[data-kd-hat-tekrar]');
    var gunler = kutu.querySelector('[data-kd-hat-gunler]');
    if (!tekrar || !gunler) return;
    gunler.hidden = tekrar.value !== 'haftalik';
  }

  window.kdGunKurucular.push(function (kok) {
  bul(kok, '[data-kd-hat-alanlar]').forEach(function (kutu) {
    var tekrar = kutu.querySelector('[data-kd-hat-tekrar]');
    if (tekrar) tekrar.addEventListener('change', function () { gunleriGuncelle(kutu); });
    gunleriGuncelle(kutu);
  });

  // "Hatırlatıcı" / "Hatırlatıcı ekle": the fields show only while the switch is on. On the sheet of a row that has no reminder yet there is
  // nothing to save while it is off; on one that has, saving with the switch off takes the reminder away (the form goes to that handler).
  bul(kok, 'form').forEach(function (form) {
    var ac = form.querySelector('[data-kd-hat-ac]');
    var kutu = form.querySelector('[data-kd-hat-kutu]');
    if (!ac || !kutu) return;
    var kaydet = form.querySelector('[data-kd-hat-kaydet]');
    var kaldir = form.dataset.kdKaldir;
    var adres = form.getAttribute('action');
    function guncelle() {
      kutu.hidden = !ac.checked;
      if (kaydet) kaydet.hidden = !ac.checked && !kaldir;
    }
    ac.addEventListener('change', guncelle);
    form.addEventListener('submit', function () {
      if (kaldir) form.setAttribute('action', ac.checked ? adres : kaldir);
    });
    guncelle();
  });
  });
})();

// Bugün and Takvim: a short message in the corner (the layout's own toast is for the page that has just come back from a post).
window.kdBildir = function (mesaj, hata) {
  var kutu = document.createElement('div');
  kutu.className = 'kd-gun-toast' + (hata ? ' is-hata' : '');
  kutu.setAttribute('role', hata ? 'alert' : 'status');
  kutu.textContent = mesaj;
  document.body.appendChild(kutu);
  setTimeout(function () { kutu.classList.add('is-gizli'); }, hata ? 4500 : 2200);
  setTimeout(function () { kutu.remove(); }, hata ? 5000 : 2700);
};

// The checks of the forms (T06): the same words the server uses, said next to the form before anything is sent. Without JavaScript the browser's
// own checks (required, min, max) hold and the server checks again.
(function () {
  var bul = window.kdBul;
  function etiket(girdi) {
    var span = girdi.closest('label, .kd-hat-alan') && girdi.closest('label, .kd-hat-alan').querySelector('span');
    return span ? span.textContent.trim() : 'Değer';
  }

  function dogrula(form) {
    var baslik = form.querySelector('[data-kd-baslik]');
    if (baslik) {
      if (baslik.value.trim() === '') return { mesaj: 'Başlık zorunlu.', alan: baslik };
      if (baslik.value.length > 200) return { mesaj: 'Başlık en çok 200 karakter olabilir.', alan: baslik };
    }
    var sayilar = form.querySelectorAll('input[type="number"]');
    for (var i = 0; i < sayilar.length; i++) {
      var s = sayilar[i];
      if (s.value === '') continue;
      var d = Number(s.value);
      var en = Number(s.min || 1), cok = Number(s.max || 1440);
      if (!Number.isInteger(d) || d < en || d > cok) return { mesaj: etiket(s) + ' ' + en + ' ile ' + cok + ' arasında bir tam sayı olmalı.', alan: s };
    }
    var saatler = form.querySelectorAll('input[type="time"]');
    for (var j = 0; j < saatler.length; j++) {
      if (saatler[j].value !== '' && !/^\d{1,2}:\d{2}$/.test(saatler[j].value)) return { mesaj: etiket(saatler[j]) + ' SS:DD biçiminde olmalı.', alan: saatler[j] };
    }
    return null;
  }

  window.kdGunKurucular.push(function (kok) {
  bul(kok, '[data-kd-form]').forEach(function (form) {
    form.noValidate = true;
    var hataKutusu = form.querySelector('[data-kd-hata]');
    form.addEventListener('submit', function (e) {
      var hata = dogrula(form);
      if (!hata) return;
      e.preventDefault();
      if (hataKutusu) { hataKutusu.textContent = hata.mesaj; hataKutusu.hidden = false; }
      hata.alan.setAttribute('aria-invalid', 'true');
      hata.alan.focus();
    });
    form.addEventListener('input', function (e) {
      if (hataKutusu) hataKutusu.hidden = true;
      if (e.target.removeAttribute) e.target.removeAttribute('aria-invalid');
    });
  });

  // 15 dk, 30 dk, 1 sa, 2 sa: a tap puts the minutes in the estimate field (tapping the same one again clears it).
  bul(kok, '[data-kd-yapilacak]').forEach(function (form) {
    var tahmin = form.querySelector('[data-kd-tahmin]');
    var dugmeler = form.querySelectorAll('[data-kd-sure]');
    if (!tahmin) return;
    function isaretle() {
      dugmeler.forEach(function (d) {
        var secili = d.dataset.kdSure === tahmin.value;
        d.classList.toggle('is-active', secili);
        d.setAttribute('aria-pressed', String(secili));
      });
    }
    dugmeler.forEach(function (d) {
      d.addEventListener('click', function () {
        tahmin.value = tahmin.value === d.dataset.kdSure ? '' : d.dataset.kdSure;
        tahmin.dispatchEvent(new Event('input', { bubbles: true }));
      });
    });
    tahmin.addEventListener('input', isaretle);
    isaretle();
  });

  // "Göreve bağla": the search narrows the list. Until the person picks a priority the task's own shows and none is sent, so the server gives
  // the to-do the task's; an empty title takes the task's.
  bul(kok, '[data-kd-yapilacak]').forEach(function (form) {
    var gorev = form.querySelector('[data-kd-gorev]');
    if (!gorev) return;
    var ara = form.querySelector('[data-kd-gorev-ara]');
    var baslik = form.querySelector('[data-kd-baslik]');
    var oncelikler = form.querySelectorAll('[data-kd-oncelik] input');
    var hepsi = Array.prototype.slice.call(gorev.options, 1);
    var elle = false;
    oncelikler.forEach(function (o) { o.addEventListener('change', function () { elle = true; }); });

    ara.addEventListener('input', function () {
      var aranan = ara.value.trim().toLocaleLowerCase('tr');
      var secili = gorev.value;
      gorev.length = 1;
      hepsi.forEach(function (o) {
        if (o.value === secili || o.text.toLocaleLowerCase('tr').indexOf(aranan) >= 0) gorev.add(o);
      });
      gorev.value = secili;
    });
    gorev.addEventListener('change', function () {
      var secilen = gorev.options[gorev.selectedIndex];
      if (!elle) {
        var oncelik = (secilen && secilen.dataset.oncelik) || 'normal';
        oncelikler.forEach(function (o) { o.checked = o.value === oncelik; });
      }
      if (gorev.value && baslik.value.trim() === '') baslik.value = secilen.text.split(' · ')[0];
    });
    form.addEventListener('submit', function (e) {
      if (e.defaultPrevented || elle || !gorev.value) return;
      oncelikler.forEach(function (o) { o.disabled = true; });
    });
    window.addEventListener('pageshow', function () { oncelikler.forEach(function (o) { o.disabled = false; }); });
  });

  // The window of a new to-do opens with the cursor in the title.
  bul(kok, '#yeni-pencere').forEach(function (yeniPencere) {
    yeniPencere.addEventListener('shown.bs.modal', function () { yeniPencere.querySelector('[data-kd-baslik]').focus(); });
  });

  // The sheet of a row: "Düzenle" and "Gerçek süre" open their part, "Hatırlatıcı" turns the switch on and goes to it.
  bul(kok, '[data-kd-sayfa]').forEach(function (pencere) {
    var dugmeler = pencere.querySelectorAll('[data-kd-ac]');
    function goster(ad) {
      pencere.querySelectorAll('[data-kd-bolum]').forEach(function (b) { b.hidden = b.dataset.kdBolum !== ad; });
      dugmeler.forEach(function (d) {
        if (d.hasAttribute('aria-expanded')) d.setAttribute('aria-expanded', String(d.dataset.kdAc === ad));
      });
    }
    dugmeler.forEach(function (dugme) {
      dugme.addEventListener('click', function () {
        var ad = dugme.dataset.kdAc;
        if (ad === 'hatirlatici') {
          goster('');
          var ac = pencere.querySelector('[data-kd-hat-form] [data-kd-hat-ac]');
          ac.checked = true;
          ac.dispatchEvent(new Event('change'));
          ac.focus();
          ac.scrollIntoView({ block: 'nearest' });
          return;
        }
        var bolum = pencere.querySelector('[data-kd-bolum="' + ad + '"]');
        goster(bolum.hidden ? ad : '');
        var ilk = !bolum.hidden && bolum.querySelector('input:not([type="hidden"])');
        if (ilk) ilk.focus();
      });
    });
    pencere.addEventListener('hidden.bs.modal', function () { goster(''); });
  });

  // "Liste | Saat saat" on a narrow screen (from 992px both show). The choice is kept for the next load of the page.
  bul(kok, '[data-kd-gun-kok]').forEach(function (kok) {
    var secici = kok.querySelector('[data-kd-gorunum-secici]');
    if (!secici) return;
    function sec(mod) {
      kok.dataset.kdMod = mod;
      secici.querySelectorAll('[data-kd-gorunum]').forEach(function (d) { d.setAttribute('aria-pressed', String(d.dataset.kdGorunum === mod)); });
      document.dispatchEvent(new CustomEvent('kd:gorunum'));
    }
    secici.hidden = false;
    secici.addEventListener('click', function (e) {
      var dugme = e.target.closest('[data-kd-gorunum]');
      if (!dugme) return;
      sessionStorage.setItem('kd-gorunum', dugme.dataset.kdGorunum);
      sec(dugme.dataset.kdGorunum);
    });
    sec(sessionStorage.getItem('kd-gorunum') === 'saat' ? 'saat' : 'liste');
  });

  // A form that asks first ("Sil").
  bul(kok, 'form[data-kd-onay]').forEach(function (form) {
    form.addEventListener('submit', function (e) {
      if (!window.confirm(form.dataset.kdOnay)) e.preventDefault();
    });
  });
  });
})();

// Dragging to reorder (SortableJS), the same everywhere: a mouse drags at once, a finger after a short press.
window.kdSurukle = function (liste, ayar) {
  if (typeof Sortable === 'undefined') return;
  new Sortable(liste, Object.assign({
    delay: 300,
    delayOnTouchOnly: true,
    touchStartThreshold: 8,
    animation: 150,
    ghostClass: 'is-surukleniyor',
    preventOnFilter: false,
    // The library's own dragging works on a button or a link in every browser.
    forceFallback: true,
    fallbackTolerance: 4
  }, ayar));
};

// Bugün and Takvim: the to-dos without an hour are dragged to reorder. The order is written by one call (handler=Sira); a to-do cannot cross
// into another priority (the list shows the higher ones first anyway).
(function () {
  function belirtec() {
    var girdi = document.querySelector('input[name="__RequestVerificationToken"]');
    return girdi ? girdi.value : '';
  }

  window.kdGunKurucular.push(function (kok) {
  window.kdBul(kok, '[data-kd-siralama="true"]').forEach(function (liste) {
    window.kdSurukle(liste, {
      draggable: '.kd-is[data-kd-surukle="true"]',
      // The row itself is a button: only the box is left out.
      filter: '.kd-satir-islem, .kd-satir-islem *',
      onMove: function (e) {
        var yan = e.related;
        return !(yan && yan.dataset.kdSurukle === 'true' && yan.dataset.oncelik !== e.dragged.dataset.oncelik);
      },
      onEnd: function (e) {
        if (e.oldIndex === e.newIndex) return;
        var kimlikler = Array.prototype.map.call(
          liste.querySelectorAll('.kd-is[data-kd-surukle="true"]'), function (satir) { return satir.dataset.kdOge; });
        fetch(window.location.pathname + '?handler=Sira&tarih=' + encodeURIComponent(liste.dataset.kdGun), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'RequestVerificationToken': belirtec() },
          body: JSON.stringify({ kimlikler: kimlikler })
        }).then(function (yanit) {
          return yanit.json().catch(function () { return { tamam: yanit.ok }; });
        }).then(function (sonuc) {
          if (sonuc.tamam) { window.kdBildir('Sıra kaydedildi'); return; }
          window.kdBildir(sonuc.mesaj || 'Sıra kaydedilemedi.', true);
          setTimeout(function () { window.location.reload(); }, 1800);
        }).catch(function () {
          window.kdBildir('Sıra kaydedilemedi; bağlantıyı kontrol et.', true);
          setTimeout(function () { window.location.reload(); }, 1800);
        });
      }
    });
  });
  });
})();

window.kdGunKur = function (kok) { window.kdGunKurucular.forEach(function (kur) { kur(kok); }); };
window.kdGunKur(document);

// Brings the page up to date without loading it again (a reload flashes): reads it once more and swaps the parts that follow from the day's
// to-dos, or the habit list. The hour grid stays; `kd:gun-yenilendi` hands it the fresh page. Falls back to a reload when the page cannot be
// read; the habit list only says so (offline, a reload would lose the page).
(function () {
  var sira = 0;
  // Each of these may also come or go (the "Bir kısmını devret" window only stands on a day that is too full).
  var PARCALAR = ['.kd-ozet', '#devret-pencere', '[data-kd-gun-kok] > .kd-bolum-basligi', '[data-kd-gun-kok] .kd-gun-liste', '.kd-takvim .kd-ay',
    '[aria-labelledby="yaklasan-baslik"]', '#kd-aliskanlik-icerik', '#kd-bugun-aliskanlik'];
  var KOK = '[data-kd-gun-kok], #kd-aliskanlik-icerik';

  // What the person has in hand on the habit list or the strip: the focused control, a number typed but not saved, the chosen cover, how far
  // the strip is scrolled.
  function sakla() {
    var icerik = document.querySelector('#kd-aliskanlik-icerik, #kd-bugun-aliskanlik');
    if (!icerik) return null;
    var odak = icerik.contains(document.activeElement) ? document.activeElement.getAttribute('data-kd-odak') : null;
    var yazilan = Array.prototype.filter.call(icerik.querySelectorAll('input[type="number"][data-kd-odak]'),
      function (g) { return g.value !== g.defaultValue; }).map(function (g) { return [g.getAttribute('data-kd-odak'), g.value]; });
    var kapaklar = Array.prototype.map.call(icerik.querySelectorAll('input[type="radio"]:checked'), function (g) { return [g.name, g.value]; });
    var serit = icerik.querySelector('.kd-serit');
    return { odak: odak, yazilan: yazilan, kapaklar: kapaklar, kaydirma: serit ? serit.scrollLeft : 0 };
  }

  function geriKoy(eldeki) {
    if (!eldeki) return;
    var serit = document.querySelector('.kd-serit');
    if (serit) serit.scrollLeft = eldeki.kaydirma;
    function bul(ad) { return document.querySelector('[data-kd-odak="' + ad + '"]'); }
    eldeki.yazilan.forEach(function (y) { var g = bul(y[0]); if (g) g.value = y[1]; });
    eldeki.kapaklar.forEach(function (k) {
      var g = document.querySelector('input[type="radio"][name="' + k[0] + '"][value="' + k[1] + '"]');
      if (g) g.checked = true;
    });
    var odakli = eldeki.odak && bul(eldeki.odak);
    if (odakli) odakli.focus({ preventScroll: true });
  }

  function yerlestir(eski, yeni, sonrasi) {
    if (yeni) {
      yeni = document.importNode(yeni, true);
      if (eski) eski.replaceWith(yeni); else sonrasi.after(yeni);
      window.kdGunKur(yeni);
    } else if (eski) {
      eski.remove();
    }
  }

  function uygula(sayfa) {
    // A card that is being dragged is not taken from under the finger.
    if (document.querySelector('.kd-habit.sortable-chosen')) {
      setTimeout(function () { uygula(sayfa); }, 300);
      return;
    }
    var eldeki = sakla();
    // A card's window was moved to the body when it opened; the fresh list brings its own.
    document.querySelectorAll('body > [data-kd-kart-penceresi]').forEach(function (p) { p.remove(); });
    PARCALAR.forEach(function (secici) {
      yerlestir(document.querySelector(secici), sayfa.querySelector(secici), document.querySelector('.kd-ozet') || document.querySelector('[data-kd-gun-kok]'));
    });
    geriKoy(eldeki);
    var kok = document.querySelector(KOK);
    var yeniler = Array.prototype.slice.call(sayfa.querySelectorAll('[data-kd-sayfa]'));
    var kalan = yeniler.map(function (p) { return p.id; });
    document.querySelectorAll('[data-kd-sayfa]').forEach(function (p) { if (kalan.indexOf(p.id) < 0) p.remove(); });
    yeniler.forEach(function (p) { yerlestir(document.getElementById(p.id), p, kok); });
    document.dispatchEvent(new CustomEvent('kd:gun-yenilendi', { detail: sayfa }));
  }

  window.kdGunYenile = function () {
    var benim = ++sira;
    return fetch(window.location.href, { headers: { 'Accept': 'text/html' } }).then(function (yanit) {
      if (!yanit.ok) throw new Error(String(yanit.status));
      return yanit.text();
    }).then(function (html) {
      // A later change has asked again: its answer is the fresher one.
      if (benim !== sira) return;
      var sayfa = new DOMParser().parseFromString(html, 'text/html');
      if (!sayfa.querySelector(KOK)) throw new Error('not the page');
      // An open window is left alone; the page follows when it closes.
      var acik = document.querySelector('.modal.show');
      if (acik) acik.addEventListener('hidden.bs.modal', function () { if (benim === sira) uygula(sayfa); }, { once: true });
      else uygula(sayfa);
    }).catch(function () {
      if (benim !== sira) return;
      if (document.getElementById('kd-aliskanlik-icerik')) window.kdBildir('Sayfa güncellenemedi; bağlantıyı kontrol et.', true);
      else window.location.reload();
    });
  };
})();

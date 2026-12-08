// Bugün and Takvim: the reminder fields of a form. The weekly days show only while the repeat is "Her hafta", and the fields of the
// new-item form show only while "Hatırlatıcı kur" is ticked. Without JavaScript everything stays visible and the server ignores what
// does not apply (days for another repeat, the fields of an unticked reminder).
(function () {
  function gunleriGuncelle(kutu) {
    var tekrar = kutu.querySelector('[data-kd-hat-tekrar]');
    var gunler = kutu.querySelector('[data-kd-hat-gunler]');
    if (!tekrar || !gunler) return;
    gunler.hidden = tekrar.value !== 'haftalik';
  }

  document.querySelectorAll('[data-kd-hat-alanlar]').forEach(function (kutu) {
    var tekrar = kutu.querySelector('[data-kd-hat-tekrar]');
    if (tekrar) tekrar.addEventListener('change', function () { gunleriGuncelle(kutu); });
    gunleriGuncelle(kutu);
  });

  document.querySelectorAll('[data-kd-yeni-oge]').forEach(function (form) {
    var ac = form.querySelector('[data-kd-hat-ac]');
    var kutu = form.querySelector('[data-kd-hat-kutu]');
    if (!ac || !kutu) return;
    function guncelle() { kutu.hidden = !ac.checked; }
    ac.addEventListener('change', guncelle);
    guncelle();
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

  document.querySelectorAll('[data-kd-form]').forEach(function (form) {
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
  document.querySelectorAll('[data-kd-yeni-oge]').forEach(function (form) {
    var tahmin = form.querySelector('[data-kd-tahmin]');
    var dugmeler = form.querySelectorAll('[data-kd-sure]');
    if (!tahmin) return;
    function isaretle() {
      dugmeler.forEach(function (d) { d.classList.toggle('is-active', d.dataset.kdSure === tahmin.value); });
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

  // A form that asks first ("Sil").
  document.querySelectorAll('form[data-kd-onay]').forEach(function (form) {
    form.addEventListener('submit', function (e) {
      if (!window.confirm(form.dataset.kdOnay)) e.preventDefault();
    });
  });
})();

// Bugün and Takvim: the to-dos without an hour are dragged to reorder (SortableJS): a mouse drags at once, a finger after a short press. The order is
// written by one call (handler=Sira); a to-do cannot cross into another priority (the list shows the higher ones first anyway).
(function () {
  if (typeof Sortable === 'undefined') return;

  function belirtec() {
    var girdi = document.querySelector('input[name="__RequestVerificationToken"]');
    return girdi ? girdi.value : '';
  }

  document.querySelectorAll('[data-kd-siralama="true"]').forEach(function (liste) {
    new Sortable(liste, {
      draggable: '.kd-oge[data-kd-surukle="true"]',
      delay: 300,
      delayOnTouchOnly: true,
      touchStartThreshold: 8,
      animation: 150,
      ghostClass: 'is-surukleniyor',
      filter: 'button, input, select, textarea, a, label',
      preventOnFilter: false,
      onMove: function (e) {
        var yan = e.related;
        return !(yan && yan.dataset.kdSurukle === 'true' && yan.dataset.oncelik !== e.dragged.dataset.oncelik);
      },
      onEnd: function (e) {
        if (e.oldIndex === e.newIndex) return;
        var kimlikler = Array.prototype.map.call(
          liste.querySelectorAll('.kd-oge[data-kd-surukle="true"]'), function (satir) { return satir.dataset.kdOge; });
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
})();

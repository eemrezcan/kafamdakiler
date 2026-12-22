// Bugün and Takvim: the hour-by-hour view of the chosen day (FullCalendar timeGrid, wwwroot/lib). Drag a to-do's block and its hour changes, pull
// its bottom edge and its estimate changes, drop an hourless to-do from the tray on the grid and it takes that hour. Each change is one call to the
// page's own handler (handler=Saat); after it the list and the weight of the day follow without a reload (kdGunYenile, gun.js). Events and reminders do not move.
(function () {
  var kutu = document.querySelector('[data-kd-saatsaat]');
  if (!kutu || typeof FullCalendar === 'undefined') return;

  var veri = JSON.parse(kutu.querySelector('[data-kd-fc-veri]').getAttribute('data-kd-fc-veri'));
  var yazilabilir = kutu.dataset.kdYazilabilir === 'true';
  var el = kutu.querySelector('[data-kd-fc]');
  var olaylar = veri.olaylar;

  function belirtec() {
    var girdi = kutu.querySelector('input[name="__RequestVerificationToken"]');
    return girdi ? girdi.value : '';
  }

  function ikili(n) { return (n < 10 ? '0' : '') + n; }

  // The hours on show: the day's own span, never less than 07:00-22:00.
  var ilk = 7, son = 22;
  olaylar.forEach(function (o) {
    if (o.allDay) return;
    var b = new Date(o.start), e = new Date(o.end);
    ilk = Math.min(ilk, b.getHours());
    var bitis = e.getDate() !== b.getDate() ? 24 : e.getHours() + (e.getMinutes() > 0 ? 1 : 0);
    son = Math.max(son, bitis);
  });

  function gonder(govde) {
    return fetch(window.location.pathname + '?handler=Saat&tarih=' + encodeURIComponent(veri.gun), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'RequestVerificationToken': belirtec() },
      body: JSON.stringify(govde)
    }).then(function (yanit) {
      return yanit.json().catch(function () { return { tamam: yanit.ok }; });
    });
  }

  function tamamla(sonuc, geriAl) {
    if (sonuc.tamam) { window.kdGunYenile(); return; }
    window.kdBildir(sonuc.mesaj || 'Kaydedilemedi.', true);
    if (geriAl) geriAl();
  }

  function hata(geriAl) {
    window.kdBildir('Kaydedilemedi; bağlantıyı kontrol et.', true);
    if (geriAl) geriAl();
  }

  // A block: the title and, under it, "10:00–11:00".
  function saatMetni(an) { return ikili(an.getHours()) + ':' + ikili(an.getMinutes()); }
  function blok(bilgi) {
    var olay = bilgi.event;
    var baslik = document.createElement('div');
    baslik.className = 'kd-fc-baslik';
    baslik.textContent = olay.title;
    var dugumler = [baslik];
    if (!olay.allDay && olay.end) {
      var saat = document.createElement('div');
      saat.className = 'kd-fc-saat';
      saat.textContent = saatMetni(olay.start) + '–' + saatMetni(olay.end);
      dugumler.push(saat);
    }
    return { domNodes: dugumler };
  }

  // A tap on a block opens the sheet of its row, the same as in the list.
  function ac(kimlik) {
    var pencere = document.querySelector('[data-kd-sayfa="' + CSS.escape(kimlik) + '"]');
    if (pencere && typeof bootstrap !== 'undefined') bootstrap.Modal.getOrCreateInstance(pencere).show();
  }

  var takvim = new FullCalendar.Calendar(el, {
    locale: 'tr',
    initialView: 'timeGridDay',
    initialDate: veri.gun,
    headerToolbar: false,
    allDaySlot: olaylar.some(function (o) { return o.allDay; }),
    allDayText: 'Tüm gün',
    slotDuration: '00:30:00',
    snapDuration: '00:15:00',
    slotLabelFormat: { hour: '2-digit', minute: '2-digit', hour12: false },
    eventTimeFormat: { hour: '2-digit', minute: '2-digit', hour12: false },
    slotMinTime: ikili(ilk) + ':00:00',
    slotMaxTime: ikili(Math.min(son, 24)) + ':00:00',
    nowIndicator: true,
    // As tall as its hours: the page scrolls, the grid has no scroll bar of its own.
    height: 'auto',
    eventContent: blok,
    eventClick: function (bilgi) { ac(bilgi.event.id); },
    eventDidMount: function (bilgi) {
      bilgi.el.tabIndex = 0;
      bilgi.el.setAttribute('role', 'button');
      bilgi.el.addEventListener('keydown', function (e) {
        if (e.key !== 'Enter' && e.key !== ' ') return;
        e.preventDefault();
        ac(bilgi.event.id);
      });
    },
    editable: yazilabilir,
    droppable: yazilabilir,
    eventDurationEditable: yazilabilir,
    longPressDelay: 350,
    eventLongPressDelay: 350,
    selectable: false,
    events: olaylar,
    // A block stays inside its day.
    eventAllow: function (span) {
      return span.start.getDate() === (span.end || span.start).getDate() || (span.end && span.end.getHours() === 0 && span.end.getMinutes() === 0);
    },
    eventDrop: function (bilgi) {
      var b = bilgi.event.start;
      gonder({ kimlik: bilgi.event.id, saat: ikili(b.getHours()) + ':' + ikili(b.getMinutes()) })
        .then(function (s) { tamamla(s, bilgi.revert); }).catch(function () { hata(bilgi.revert); });
    },
    eventResize: function (bilgi) {
      var dk = Math.max(15, Math.round((bilgi.event.end - bilgi.event.start) / 60000));
      var b = bilgi.event.start;
      gonder({ kimlik: bilgi.event.id, saat: ikili(b.getHours()) + ':' + ikili(b.getMinutes()), tahminDk: dk })
        .then(function (s) { tamamla(s, bilgi.revert); }).catch(function () { hata(bilgi.revert); });
    },
    eventReceive: function (bilgi) {
      var b = bilgi.event.start;
      gonder({ kimlik: bilgi.event.id, saat: ikili(b.getHours()) + ':' + ikili(b.getMinutes()) })
        .then(function (s) { tamamla(s, function () { bilgi.revert(); }); }).catch(function () { hata(function () { bilgi.revert(); }); });
    }
  });
  takvim.render();

  // The tray: the to-dos without an hour.
  var tepsi = kutu.querySelector('[data-kd-tepsi]');
  if (tepsi && yazilabilir && FullCalendar.Draggable) {
    new FullCalendar.Draggable(tepsi, {
      itemSelector: '[data-kd-cip]',
      longPressDelay: 350,
      eventData: function (cip) {
        return { id: cip.dataset.kdCip, title: cip.dataset.baslik, duration: { minutes: Number(cip.dataset.sure) || 30 }, classNames: ['kd-fc-normal'] };
      }
    });
  }

  // The page was read again: the blocks and the tray take what it says. A block that is already right is not drawn again.
  document.addEventListener('kd:gun-yenilendi', function (e) {
    var yeniKutu = e.detail.querySelector('[data-kd-saatsaat]');
    if (!yeniKutu) return;
    var yeniOlaylar = JSON.parse(yeniKutu.querySelector('[data-kd-fc-veri]').getAttribute('data-kd-fc-veri')).olaylar;
    takvim.batchRendering(function () {
      takvim.getEvents().forEach(function (olay) {
        if (!yeniOlaylar.some(function (o) { return o.id === olay.id; })) olay.remove();
      });
      yeniOlaylar.forEach(function (o) {
        var olay = takvim.getEventById(o.id);
        if (!olay) { takvim.addEvent(o); return; }
        if (o.allDay) return;
        var b = new Date(o.start), s = new Date(o.end);
        if (+olay.start !== +b || +olay.end !== +s) olay.setDates(b, s);
        if (olay.classNames.join(' ') !== o.classNames.join(' ')) olay.setProp('classNames', o.classNames);
      });
    });
    if (tepsi) {
      var yeniTepsi = yeniKutu.querySelector('[data-kd-tepsi]');
      tepsi.hidden = !yeniTepsi;
      if (yeniTepsi) tepsi.replaceChildren.apply(tepsi, Array.prototype.map.call(yeniTepsi.childNodes, function (n) { return document.importNode(n, true); }));
    }
  });

  // Drawn while hidden ("Liste" on a narrow screen) the grid has no size: measure again when it shows.
  document.addEventListener('kd:gorunum', function () { takvim.updateSize(); });
  window.kdSaatSaat = takvim;
})();

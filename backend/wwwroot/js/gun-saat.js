// Bugün and Takvim: the hour-by-hour view of the chosen day (FullCalendar timeGrid, wwwroot/lib). Drag a to-do's block and its hour changes, pull
// its bottom edge and its estimate changes, drop an hourless to-do from the tray on the grid and it takes that hour. Each change is one call to the
// page's own handler (handler=Saat); after it the page reloads so the list and the weight of the day follow. Events and reminders do not move.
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
    if (sonuc.tamam) { window.location.reload(); return; }
    window.kdBildir(sonuc.mesaj || 'Kaydedilemedi.', true);
    if (geriAl) geriAl();
  }

  function hata(geriAl) {
    window.kdBildir('Kaydedilemedi; bağlantıyı kontrol et.', true);
    if (geriAl) geriAl();
  }

  var dar = window.matchMedia('(max-width: 575.98px)').matches;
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
    scrollTime: ikili(Math.max(ilk, 7)) + ':00:00',
    nowIndicator: true,
    height: dar ? 420 : 540,
    expandRows: true,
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
        return { id: cip.dataset.kdCip, title: cip.dataset.baslik, duration: { minutes: Number(cip.dataset.sure) || 30 }, classNames: ['kd-fc-plan'] };
      }
    });
  }

  // Drawn inside a folded block the grid has no size: measure again when it opens.
  var kapsayici = kutu.querySelector('details');
  if (kapsayici) kapsayici.addEventListener('toggle', function () { if (kapsayici.open) takvim.updateSize(); });
  window.kdSaatSaat = takvim;
})();

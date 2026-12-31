// The tasks screen: what was open stays open after the page is read again (a reload, or coming back from a write). Without JavaScript the
// server opens the project a write was made in, and the rest is closed.
(function () {
  var anahtar = 'kd-isler-acik';
  var acik;
  try {
    acik = new Set(JSON.parse(sessionStorage.getItem(anahtar) || '[]'));
  } catch (e) {
    return;
  }

  document.querySelectorAll('details[data-kd-acik]').forEach(function (d) {
    var k = d.getAttribute('data-kd-acik');
    if (d.open) acik.add(k);
    else if (acik.has(k)) d.open = true;

    d.addEventListener('toggle', function () {
      if (d.open) acik.add(k);
      else acik.delete(k);
      try {
        sessionStorage.setItem(anahtar, JSON.stringify(Array.from(acik)));
      } catch (e) { /* a full or closed store only loses the memory of what was open */ }
    });
  });
})();

// "Görev ekle": opening it goes straight to the title, "Vazgeç" empties and closes it. Without JavaScript the heading closes it.
(function () {
  document.querySelectorAll('.kd-gorev-ekle').forEach(function (kutu) {
    var form = kutu.querySelector('form');
    var baslik = form.querySelector('[name="baslik"]');
    var vazgec = form.querySelector('[data-kd-vazgec]');
    function kapat() {
      form.querySelectorAll('[name="baslik"], [name="bitis"]').forEach(function (alan) { alan.value = ''; });
      kutu.open = false;
      kutu.querySelector('summary').focus();
    }
    vazgec.hidden = false;
    vazgec.addEventListener('click', kapat);
    kutu.addEventListener('keydown', function (olay) {
      if (olay.key === 'Escape' && kutu.open) kapat();
    });
    kutu.querySelector('summary').addEventListener('click', function () {
      // The box opens after this click has been handled.
      setTimeout(function () { if (kutu.open) baslik.focus(); }, 0);
    });
  });
})();

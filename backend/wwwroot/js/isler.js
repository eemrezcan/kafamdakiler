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

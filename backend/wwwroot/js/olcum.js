// The charts of the measuring screens. A <canvas data-kd-grafik="line|bar"> takes its numbers from the JSON script named after it
// ("<id>-veri": ad, etiketler, degerler; a weight chart also noktalar: single weighings as faded dots, and hedef: a dashed line; tamSayi: a count, so the axis has no fractions). Without JavaScript the box stays hidden; the same numbers are in the table under it.
// Needs Chart.js and aliskanliklar.js (window.kdCharts, the theme colors).
(function () {
  document.querySelectorAll('canvas[data-kd-grafik]').forEach(function (canvas) {
    var kaynak = document.getElementById(canvas.id + '-veri');
    if (!kaynak || typeof Chart === 'undefined') return;
    var veri = JSON.parse(kaynak.textContent);
    var tur = canvas.getAttribute('data-kd-grafik');
    canvas.closest('[data-kd-grafik-kutusu]').hidden = false;

    window.kdCharts.draw(canvas.id, function (c) {
      // A missing value (null) is a gap: nothing is drawn across it.
      var sets = [{ label: veri.ad, data: veri.degerler, borderColor: c.hue, backgroundColor: c.hue, borderRadius: 2, borderWidth: 2,
        pointRadius: veri.noktalar ? 0 : 3, pointHitRadius: 8, spanGaps: false }];
      if (veri.noktalar) {
        sets.push({ label: veri.noktaAdi, data: veri.noktalar, borderColor: c.hueSoft, backgroundColor: c.hueSoft, showLine: false,
          pointRadius: 3 });
      }
      if (typeof veri.hedef === 'number') {
        sets.push({ label: 'Hedef', data: veri.etiketler.map(function () { return veri.hedef; }), borderColor: c.text,
          borderDash: [5, 4], borderWidth: 1.5, pointRadius: 0 });
      }
      return {
        type: tur,
        data: { labels: veri.etiketler, datasets: sets },
        options: {
          locale: 'tr-TR',
          interaction: { mode: 'index', intersect: false },
          scales: {
            x: { ticks: { color: c.text, maxTicksLimit: 6, maxRotation: 0 }, grid: { display: false } },
            y: { beginAtZero: tur === 'bar', grace: '5%', ticks: { color: c.text, precision: veri.tamSayi ? 0 : undefined }, grid: { color: c.line } }
          },
          plugins: { legend: { display: false } }
        }
      };
    });
  });
})();

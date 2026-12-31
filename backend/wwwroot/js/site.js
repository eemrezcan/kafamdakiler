// Please see documentation at https://learn.microsoft.com/aspnet/core/client-side/bundling-and-minification
// for details on configuring this project to bundle and minify static web assets.

// Write your JavaScript code.

// A modal written inside a card is moved to <body> when it opens, so the card's own layout cannot clip or offset it.
// The habit color (--kd-hue) comes from the card, so it is written on the modal before it leaves the card.
document.addEventListener('show.bs.modal', function (e) {
  var modal = e.target;
  if (modal.parentElement === document.body) return;
  var hue = getComputedStyle(modal).getPropertyValue('--kd-hue').trim();
  if (hue) modal.style.setProperty('--kd-hue', hue);
  document.body.appendChild(modal);
});

// A form that writes is sent once: a second press while the first is on its way is dropped. The mark is set after the event, so a
// form that a page's own script stops or sends itself stays usable; it is lifted after a while for one whose page does not change.
document.addEventListener('submit', function (e) {
  var form = e.target;
  if (form.method !== 'post') return;
  if (form.hasAttribute('data-kd-gonderildi')) {
    e.preventDefault();
    return;
  }
  setTimeout(function () {
    if (e.defaultPrevented) return;
    form.setAttribute('data-kd-gonderildi', '');
    setTimeout(function () { form.removeAttribute('data-kd-gonderildi'); }, 8000);
  }, 0);
});
// "Back" brings the page as it was left.
window.addEventListener('pageshow', function () {
  document.querySelectorAll('[data-kd-gonderildi]').forEach(function (f) { f.removeAttribute('data-kd-gonderildi'); });
});

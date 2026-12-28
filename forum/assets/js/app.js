/* Klassik Neo – kleine Helfer ohne Abhängigkeiten */
(function () {
  'use strict';
  var root = document.documentElement;


  // Kategorien ein-/ausklappen, Zustand merken
  var collapsed = {};
  try { collapsed = JSON.parse(localStorage.getItem('kn-collapsed') || '{}'); } catch (e) {}
  document.querySelectorAll('[data-collapsible]').forEach(function (sec) {
    var btn = sec.querySelector('[data-collapse]');
    if (!btn) return;
    var key = sec.id;
    var apply = function (state) {
      if (state) sec.setAttribute('data-collapsed', ''); else sec.removeAttribute('data-collapsed');
      btn.setAttribute('aria-expanded', state ? 'false' : 'true');
    };
    apply(!!collapsed[key]);
    btn.addEventListener('click', function () {
      collapsed[key] = !collapsed[key];
      apply(collapsed[key]);
      try { localStorage.setItem('kn-collapsed', JSON.stringify(collapsed)); } catch (e) {}
    });
  });

  // Sicherheitsabfrage vor Löschen o. Ä.
  document.addEventListener('submit', function (ev) {
    var form = ev.target;
    var msg = form.getAttribute('data-confirm');
    var btn = ev.submitter;
    if (btn && btn.getAttribute('data-confirm-btn')) msg = btn.getAttribute('data-confirm-btn');
    if (msg && !window.confirm(msg)) ev.preventDefault();
  });

  // „Alle auswählen“
  document.querySelectorAll('[data-check-all]').forEach(function (all) {
    all.addEventListener('change', function () {
      var form = all.closest('form');
      form.querySelectorAll('input[name="ids[]"]').forEach(function (c) { c.checked = all.checked; });
    });
  });

  // BBCode-Werkzeugleiste
  document.querySelectorAll('.editor').forEach(function (ed) {
    var ta = ed.querySelector('textarea');
    ed.querySelectorAll('[data-bb]').forEach(function (b) {
      b.addEventListener('click', function () {
        var tag = b.getAttribute('data-bb');
        var s = ta.selectionStart, e = ta.selectionEnd, sel = ta.value.slice(s, e);
        var open = '[' + tag + ']', close = '[/' + tag + ']';
        if (tag === 'url' && sel && !/^https?:\/\//.test(sel)) {
          var href = window.prompt('Adresse des Links (https://…)', 'https://');
          if (!href) return;
          open = '[url=' + href + ']';
        }
        ta.setRangeText(open + sel + close, s, e, 'end');
        if (!sel) ta.selectionStart = ta.selectionEnd = s + open.length;
        ta.focus();
      });
    });
    // Strg/Cmd + Enter sendet
    ta.addEventListener('keydown', function (ev) {
      if (ev.key === 'Enter' && (ev.ctrlKey || ev.metaKey) && ta.form) ta.form.requestSubmit();
    });
  });

  // Offene Menüs bei Klick außerhalb schließen
  document.addEventListener('click', function (ev) {
    document.querySelectorAll('details.usermenu[open], details.dropdown[open]').forEach(function (d) {
      if (!d.contains(ev.target)) d.removeAttribute('open');
    });
  });
})();


/* Profilbild: im Browser auf 512 px verkleinern (Handyfotos sind oft größer als das Upload-Limit des Servers). */
document.querySelectorAll('[data-avatar-input]').forEach(function (inp) {
  inp.addEventListener('change', async function () {
    var f = inp.files && inp.files[0];
    if (!f) return;
    var form = inp.form;
    try {
      if (f.type !== 'image/gif' && window.createImageBitmap && window.DataTransfer) {
        var bmp = await createImageBitmap(f);
        var s = Math.min(bmp.width, bmp.height), z = Math.min(512, s);
        var c = document.createElement('canvas');
        c.width = c.height = z;
        c.getContext('2d').drawImage(bmp, (bmp.width - s) / 2, (bmp.height - s) / 2, s, s, 0, 0, z, z);
        var blob = await new Promise(function (ok) { c.toBlob(ok, 'image/jpeg', 0.9); });
        if (blob) {
          var dt = new DataTransfer();
          dt.items.add(new File([blob], 'avatar.jpg', { type: 'image/jpeg' }));
          inp.files = dt.files;
        }
      }
    } catch (e) { /* dann geht das Original hoch */ }
    form.submit();
  });
});

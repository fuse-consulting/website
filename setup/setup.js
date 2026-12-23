// The installation page only: shows the Mac or the Windows steps, copies the line.
(function () {
    var choix = document.querySelector('.choix');
    var boutons = choix.querySelectorAll('button');
    function montrer(os) {
        document.querySelectorAll('.os').forEach(function (b) { b.classList.toggle('is-on', b.dataset.os === os); });
        boutons.forEach(function (b) { b.setAttribute('aria-pressed', String(b.dataset.choix === os)); });
    }
    choix.hidden = false;
    document.body.classList.add('a-choisi');
    boutons.forEach(function (b) { b.addEventListener('click', function () { montrer(b.dataset.choix); }); });
    montrer(/Windows/i.test(navigator.userAgent) ? 'win' : 'mac');
    document.querySelectorAll('.copier').forEach(function (b) {
        b.addEventListener('click', function () {
            var code = b.parentNode.querySelector('code'), avant = b.textContent;
            navigator.clipboard.writeText(code.textContent).then(function () {
                b.textContent = b.dataset.fait;
                setTimeout(function () { b.textContent = avant; }, 2000);
            }, function () {
                getSelection().selectAllChildren(code);
            });
        });
    });
})();

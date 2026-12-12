// Showcase demo picker.
(function () {
  var active = null, dispose = null;
  function init() {
    var root = document.querySelector(".zv-live-demo");
    if (root === active) return;
    if (dispose) dispose();
    active = root;
    dispose = null;
    if (!root) return;
    var frame = root.querySelector("iframe");
    var open = root.querySelector("[data-open]");
    var spin = root.querySelector(".zv-spin"), tm;
    if (!frame) return;
    function busy(on) {
      clearTimeout(tm);
      if (!spin) return;
      spin.classList.toggle("off", !on);
      if (on) tm = setTimeout(function () { busy(false); }, 30000);
    }
    function ready(e) {
      if (e.data === "zarvan-ready" && e.source === frame.contentWindow) busy(false);
    }
    window.addEventListener("message", ready);
    var buttons = Array.from(root.querySelectorAll("button[data-demo], button[data-query]"));
    var hint = root.querySelector(".zv-live-hint");
    var handlers = buttons.map(function (btn) {
      var handler = function () {
        buttons.forEach(function (b) { b.classList.toggle("is-active", b === btn); });
        var src = (root.dataset.app || "app/") + "?" + (btn.dataset.query || "demo=" + btn.dataset.demo);
        busy(true);
        frame.src = src;
        if (open) open.href = src;
        if (hint && btn.dataset.hint) hint.textContent = btn.dataset.hint;
      };
      btn.addEventListener("click", handler);
      return handler;
    });
    dispose = function () {
      clearTimeout(tm);
      window.removeEventListener("message", ready);
      buttons.forEach(function (btn, i) { btn.removeEventListener("click", handlers[i]); });
    };
    busy(true);
  }
  if (window.document$) window.document$.subscribe(init);
  else if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init, { once: true });
  else init();
})();

// Keep the light/dark choice in step with the landing page (same origin, key `zv-theme`).
(function () {
  var KEY = "zv-theme";
  function read() { try { return localStorage.getItem(KEY); } catch (e) { return null; } }
  function write(v) { try { localStorage.setItem(KEY, v); } catch (e) {} }
  function scheme() { return document.body.getAttribute("data-md-color-scheme") === "slate" ? "dark" : "light"; }
  var observer;
  function sync() {
    if (!document.body) return;
    if (observer) observer.disconnect();
    var want = read();
    if (want && want !== scheme()) {
      var input = document.querySelector('input[name="__palette"][data-md-color-scheme="' + (want === "dark" ? "slate" : "default") + '"]');
      if (input) input.click();
    }
    observer = new MutationObserver(function () { write(scheme()); });
    observer.observe(document.body, { attributes: true, attributeFilter: ["data-md-color-scheme"] });
  }
  if (window.document$) window.document$.subscribe(sync);
  else if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", sync, { once: true });
  else sync();
})();

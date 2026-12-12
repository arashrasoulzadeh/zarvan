// Pages under /fa/ are Persian.
(function () {
  function apply() {
    if (document.body) document.body.classList.toggle("zv-rtl", /\/fa(\/|$)/.test(location.pathname));
  }
  if (window.document$) window.document$.subscribe(apply);
  else if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", apply, { once: true });
  else apply();
})();

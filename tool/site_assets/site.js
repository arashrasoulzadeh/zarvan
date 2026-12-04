// ZARVAN Unified Website Runtime — Theme sync, Language sync, Instant Search (Cmd+K),
// Sidebar drawer, Code Copy, AI Copy Markdown, Tabbed blocks, Package Filters, Live Showcase & TOC ScrollSpy.
(function () {
  var root = document.documentElement;
  var lang = root.getAttribute("lang") === "fa" ? "fa" : "en";
  var siteBase = root.getAttribute("data-base") || "/";

  /* 1. Sync Theme (`zv-theme`) & Language (`zv-lang`) with landing/index.html */
  try { localStorage.setItem("zv-lang", lang); } catch (e) {}
  var savedTheme = null;
  try { savedTheme = localStorage.getItem("zv-theme"); } catch (e) {}
  function setTheme(t) {
    root.setAttribute("data-theme", t);
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.content = t === "light" ? "#fbf9f4" : "#090b0f";
    try { localStorage.setItem("zv-theme", t); } catch (e) {}
  }
  setTheme(savedTheme || (matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark"));
  var themeBtn = document.getElementById("zv-theme");
  if (themeBtn) {
    themeBtn.addEventListener("click", function () {
      setTheme(root.getAttribute("data-theme") === "light" ? "dark" : "light");
    });
  }

  /* 2. Mobile Sidebar Drawer + Collapsible Nav Groups */
  var sidebar = document.getElementById("zv-sidebar");
  var menuBtn = document.getElementById("zv-menu");
  if (menuBtn && sidebar) {
    menuBtn.addEventListener("click", function () {
      sidebar.classList.toggle("is-open");
    });
    document.addEventListener("click", function (e) {
      if (sidebar.classList.contains("is-open") && !sidebar.contains(e.target) && e.target !== menuBtn) {
        sidebar.classList.remove("is-open");
      }
    });
  }
  document.querySelectorAll(".zv-nav-group__title").forEach(function (t) {
    t.addEventListener("click", function () {
      t.parentElement.classList.toggle("is-collapsed");
    });
  });

  /* 3. Clipboard Helper */
  function copyText(text, btn) {
    var orig = btn.textContent;
    function ok() {
      btn.textContent = lang === "fa" ? "کپی شد ✓" : "Copied ✓";
      btn.classList.add("is-done");
      setTimeout(function () { btn.textContent = orig; btn.classList.remove("is-done"); }, 1800);
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(ok, ok);
    } else {
      var ta = document.createElement("textarea");
      ta.value = text; ta.style.position = "fixed"; ta.style.opacity = "0";
      document.body.appendChild(ta); ta.select();
      try { document.execCommand("copy"); } catch (e) {}
      document.body.removeChild(ta);
      ok();
    }
  }

  /* 4. Code block Copy buttons */
  document.querySelectorAll(".zv-code-copy").forEach(function (btn) {
    btn.addEventListener("click", function () {
      var pre = btn.parentElement.querySelector("pre");
      if (pre) copyText(pre.innerText, btn);
    });
  });

  /* 5. AI-Native Copy Markdown button */
  var copyMdBtn = document.getElementById("zv-copy-md");
  var rawMdLink = document.getElementById("zv-raw-md");
  if (copyMdBtn && rawMdLink) {
    copyMdBtn.addEventListener("click", function () {
      fetch(rawMdLink.getAttribute("href"))
        .then(function (r) { if (!r.ok) throw new Error("err"); return r.text(); })
        .then(function (txt) { copyText(txt, copyMdBtn); })
        .catch(function () {
          var art = document.querySelector(".zv-article");
          copyText(art ? art.innerText : document.title, copyMdBtn);
        });
    });
  }

  /* 6. Tabbed content blocks (pymdownx.tabbed) */
  document.querySelectorAll(".tabbed-set").forEach(function (set) {
    var labels = [].slice.call(set.querySelectorAll(":scope > .tabbed-labels > label"));
    var blocks = [].slice.call(set.querySelectorAll(":scope > .tabbed-content > .tabbed-block"));
    function activate(idx) {
      labels.forEach(function (l, i) { l.classList.toggle("is-active", i === idx); });
      blocks.forEach(function (b, i) { b.classList.toggle("is-active", i === idx); });
    }
    labels.forEach(function (l, i) {
      l.addEventListener("click", function (e) { e.preventDefault(); activate(i); });
    });
    if (labels.length) activate(0);
  });

  /* 7. Filterable 19-Package Explorer */
  document.querySelectorAll("[data-zv-pkg-filter]").forEach(function (bar) {
    var grid = document.getElementById(bar.getAttribute("data-zv-pkg-filter"));
    if (!grid) return;
    bar.querySelectorAll("button[data-cat]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        var cat = btn.dataset.cat;
        bar.querySelectorAll("button[data-cat]").forEach(function (b) { b.classList.toggle("is-active", b === btn); });
        grid.querySelectorAll("[data-cat]").forEach(function (c) {
          c.style.display = (cat === "all" || c.dataset.cat === cat) ? "" : "none";
        });
      });
    });
  });

  /* 8. Live Flutter Web Showcase embeds */
  document.querySelectorAll(".zv-live-demo").forEach(function (demo) {
    var frame = demo.querySelector("iframe");
    var open = demo.querySelector("[data-open]");
    var spin = demo.querySelector(".zv-spin"), tm;
    function busy(on) {
      if (!spin) return;
      spin.classList.toggle("off", !on);
      clearTimeout(tm);
      if (on) tm = setTimeout(function () { busy(false); }, 30000);
    }
    window.addEventListener("message", function (e) {
      if (e.data === "zarvan-ready" && frame && e.source === frame.contentWindow) busy(false);
    });
    busy(true);
    var hint = demo.querySelector(".zv-live-hint");
    demo.querySelectorAll("button[data-demo], button[data-query]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        demo.querySelectorAll("button[data-demo], button[data-query]").forEach(function (b) { b.classList.toggle("is-active", b === btn); });
        var src = (demo.dataset.app || "app/") + "?" + (btn.dataset.query || "demo=" + btn.dataset.demo);
        busy(true);
        if (frame) frame.src = src;
        if (open) open.href = src;
        if (hint && btn.dataset.hint) hint.textContent = btn.dataset.hint;
      });
    });
  });

  /* 9. TOC Scroll-Spy */
  var tocLinks = [].slice.call(document.querySelectorAll(".zv-toc a"));
  if (tocLinks.length && "IntersectionObserver" in window) {
    var targets = tocLinks.map(function (a) {
      var id = decodeURIComponent((a.getAttribute("href") || "").replace(/^#/, ""));
      return { a: a, el: document.getElementById(id) };
    }).filter(function (x) { return x.el; });
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          tocLinks.forEach(function (a) { a.classList.remove("is-active"); });
          var match = targets.find(function (t) { return t.el === entry.target; });
          if (match) match.a.classList.add("is-active");
        }
      });
    }, { rootMargin: "-80px 0px -70% 0px" });
    targets.forEach(function (t) { io.observe(t.el); });
  }

  /* 10. Instant Search Modal (Cmd+K / Ctrl+K / `/`) */
  var modal = document.getElementById("zv-search-modal");
  var openSearch = document.getElementById("zv-search-open");
  var input = document.getElementById("zv-search-input");
  var resultsEl = document.getElementById("zv-search-results");
  var indexData = null, selIdx = 0;

  function loadIndex() {
    if (indexData) return Promise.resolve(indexData);
    return fetch(siteBase + "search-index.json")
      .then(function (r) { return r.json(); })
      .then(function (d) { indexData = d; return d; })
      .catch(function () { return []; });
  }

  function renderResults(q) {
    if (!indexData) return;
    var query = (q || "").trim().toLowerCase();
    var pool = indexData.filter(function (item) { return item.lang === lang; });
    var hits = !query
      ? pool.slice(0, 8)
      : pool.filter(function (item) {
          return (item.title + " " + item.section + " " + item.text).toLowerCase().indexOf(query) !== -1;
        }).slice(0, 14);
    selIdx = 0;
    if (!hits.length) {
      resultsEl.innerHTML = '<div class="zv-search-empty">' + (lang === "fa" ? "نتیجه‌ای یافت نشد." : "No matching pages found.") + "</div>";
      return;
    }
    resultsEl.innerHTML = hits.map(function (h, i) {
      return '<a class="zv-search-item' + (i === 0 ? " is-sel" : "") + '" href="' + siteBase + h.url + '">' +
        "<small>" + h.section + "</small><strong>" + h.title + "</strong>" +
        (h.desc ? "<p>" + h.desc + "</p>" : "") + "</a>";
    }).join("");
  }

  function toggleModal(open) {
    if (!modal) return;
    modal.classList.toggle("is-open", open);
    if (open) {
      loadIndex().then(function () { renderResults(input.value); });
      setTimeout(function () { input && input.focus(); }, 30);
    }
  }

  if (openSearch) openSearch.addEventListener("click", function () { toggleModal(true); });
  if (modal) {
    modal.addEventListener("click", function (e) { if (e.target === modal) toggleModal(false); });
  }
  if (input) {
    input.addEventListener("input", function () { renderResults(input.value); });
    input.addEventListener("keydown", function (e) {
      var items = [].slice.call(resultsEl.querySelectorAll(".zv-search-item"));
      if (!items.length) return;
      if (e.key === "ArrowDown") { e.preventDefault(); selIdx = (selIdx + 1) % items.length; }
      else if (e.key === "ArrowUp") { e.preventDefault(); selIdx = (selIdx - 1 + items.length) % items.length; }
      else if (e.key === "Enter") { e.preventDefault(); items[selIdx].click(); return; }
      items.forEach(function (it, i) { it.classList.toggle("is-sel", i === selIdx); });
      items[selIdx].scrollIntoView({ block: "nearest" });
    });
  }
  document.addEventListener("keydown", function (e) {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
      e.preventDefault();
      toggleModal(!modal.classList.contains("is-open"));
    } else if (e.key === "/" && !/INPUT|TEXTAREA/.test(document.activeElement.tagName)) {
      e.preventDefault();
      toggleModal(true);
    } else if (e.key === "Escape" && modal && modal.classList.contains("is-open")) {
      toggleModal(false);
    }
  });
})();

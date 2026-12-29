/* mooneval site — shared behaviour: light/dark theme, custom scroll rail, input guards. */
(function () {
  var root = document.documentElement;
  var media = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  var STORE = "mooneval:theme";
  var manual = false;

  function applyTheme(effective) {
    root.dataset.effective = effective;
    root.style.colorScheme = effective;
    var label = document.getElementById("theme-label");
    var btn = document.getElementById("theme-toggle");
    if (label) label.textContent = effective === "dark" ? "Dark" : "Light";
    if (btn) {
      btn.setAttribute("aria-label", "Theme is " + effective + ". Switch to " + (effective === "dark" ? "light" : "dark") + ".");
      btn.setAttribute("aria-pressed", effective === "dark" ? "true" : "false");
    }
    window.dispatchEvent(new CustomEvent("mooneval:theme", { detail: effective }));
  }

  // A reload asks the system again; moving between pages keeps this visit's choice.
  function storedTheme() {
    try {
      var nav = performance.getEntriesByType && performance.getEntriesByType("navigation")[0];
      if (nav && nav.type === "reload") {
        sessionStorage.removeItem(STORE);
        return null;
      }
      var v = sessionStorage.getItem(STORE);
      return v === "light" || v === "dark" ? v : null;
    } catch (_) {
      return null;
    }
  }

  var saved = storedTheme();
  manual = saved !== null;
  applyTheme(saved || (media && media.matches ? "dark" : "light"));
  if (media) {
    var onMedia = function (e) { if (!manual) applyTheme(e.matches ? "dark" : "light"); };
    if (media.addEventListener) media.addEventListener("change", onMedia);
    else if (media.addListener) media.addListener(onMedia);
  }

  function initThemeToggle() {
    var btn = document.getElementById("theme-toggle");
    if (!btn) return;
    btn.addEventListener("click", function () {
      manual = true;
      var next = root.dataset.effective === "dark" ? "light" : "dark";
      try { sessionStorage.setItem(STORE, next); } catch (_) {}
      applyTheme(next);
    });
  }

  function initTopbar() {
    var bar = document.querySelector(".topbar");
    if (!bar) return;
    var mark = function () { bar.classList.toggle("scrolled", window.scrollY > 6); };
    window.addEventListener("scroll", mark, { passive: true });
    mark();
  }

  function initRail() {
    var rail = document.getElementById("rail");
    if (!rail) return;
    var track = document.getElementById("rail-track");
    var thumb = document.getElementById("rail-thumb");
    var scale = document.getElementById("rail-scale");
    var pagesBox = document.getElementById("rail-pages");
    var labelEl = document.getElementById("rail-label");
    var subEl = document.getElementById("rail-sub");
    var sections = Array.prototype.slice.call(document.querySelectorAll("[data-rail-name]"));
    if (!track || !thumb) return;

    for (var i = 0; i <= 10; i++) {
      var tick = document.createElement("i");
      tick.style.top = (i * 10) + "%";
      if (i % 5 === 0) tick.className = "big";
      if (scale) scale.appendChild(tick);
    }

    var buttons = [];
    if (pagesBox) {
      pagesBox.innerHTML = "";
      sections.forEach(function (sec, idx) {
        var b = document.createElement("button");
        b.type = "button";
        b.textContent = String(idx + 1).padStart(2, "0");
        b.title = sec.getAttribute("data-rail-name") || "";
        b.setAttribute("aria-label", "Scroll to " + (sec.getAttribute("data-rail-name") || "section " + (idx + 1)));
        if (idx === 0) b.setAttribute("data-first", "");
        if (idx === sections.length - 1) b.setAttribute("data-last", "");
        b.addEventListener("click", function (e) {
          e.stopPropagation();
          window.scrollTo({ top: Math.max(0, sec.offsetTop - 10), behavior: "smooth" });
        });
        pagesBox.appendChild(b);
        buttons.push(b);
      });
    }

    var vh = window.innerHeight;
    var maxScroll = 1;
    var table = [];

    function measure() {
      vh = window.innerHeight;
      maxScroll = Math.max(1, root.scrollHeight - vh);
      var last = Math.max(1, sections.length - 1);
      table = sections.map(function (sec, idx) {
        if (buttons[idx]) buttons[idx].style.top = (sections.length > 1 ? (idx / last) * 100 : 0) + "%";
        return { frac: Math.min(1, Math.max(0, sec.offsetTop / maxScroll)), el: sec, name: sec.getAttribute("data-rail-name") || "", top: sec.offsetTop };
      });
    }

    function render() {
      var y = window.scrollY;
      var p = Math.min(1, Math.max(0, y / maxScroll));
      var h = track.clientHeight;
      var pad = 6;
      thumb.style.top = (pad + p * (h - pad * 2)) + "px";
      track.setAttribute("aria-valuenow", String(Math.round(p * 100)));

      var active = 0;
      for (var i = 0; i < table.length; i++) {
        if (table[i].top <= y + vh * 0.42) active = i;
      }
      buttons.forEach(function (b, idx) { b.classList.toggle("on", idx === active); });
      if (labelEl && table.length) {
        var kind = rail.getAttribute("data-rail-kind") || "SECTION";
        labelEl.textContent = kind;
        if (subEl) subEl.textContent = table[active].name;
      }
      window.dispatchEvent(new CustomEvent("mooneval:rail", {
        detail: { p: p, y: y, maxScroll: maxScroll, active: active, sections: table, vh: vh }
      }));
    }

    var queued = false;
    function onScroll() {
      if (queued) return;
      queued = true;
      requestAnimationFrame(function () { queued = false; render(); });
    }

    var dragging = false;
    function scrollFromEvent(e) {
      var r = track.getBoundingClientRect();
      var pad = 6;
      var p = Math.min(1, Math.max(0, (e.clientY - r.top - pad) / (r.height - pad * 2)));
      window.scrollTo(0, p * maxScroll);
    }
    track.addEventListener("pointerdown", function (e) {
      if (e.target.closest && e.target.closest(".rail-pages")) return;
      dragging = true;
      track.classList.add("dragging");
      if (track.setPointerCapture) track.setPointerCapture(e.pointerId);
      scrollFromEvent(e);
    });
    track.addEventListener("pointermove", function (e) { if (dragging) scrollFromEvent(e); });
    function endDrag(e) {
      if (!dragging) return;
      dragging = false;
      track.classList.remove("dragging");
      try { if (track.releasePointerCapture) track.releasePointerCapture(e.pointerId); } catch (_) {}
    }
    track.addEventListener("pointerup", endDrag);
    track.addEventListener("pointercancel", endDrag);
    track.addEventListener("keydown", function (e) {
      if (e.key === "ArrowDown" || e.key === "PageDown") { window.scrollBy({ top: vh * 0.5, behavior: "smooth" }); e.preventDefault(); }
      if (e.key === "ArrowUp" || e.key === "PageUp") { window.scrollBy({ top: -vh * 0.5, behavior: "smooth" }); e.preventDefault(); }
      if (e.key === "Home") { window.scrollTo({ top: 0, behavior: "smooth" }); e.preventDefault(); }
      if (e.key === "End") { window.scrollTo({ top: maxScroll, behavior: "smooth" }); e.preventDefault(); }
    });

    window.addEventListener("scroll", onScroll, { passive: true });
    window.addEventListener("resize", function () { measure(); render(); });
    window.addEventListener("load", function () { measure(); render(); });
    measure();
    render();
  }

  function initInputGuards() {
    document.addEventListener("dragstart", function (e) {
      var t = e.target;
      if (t && t.closest && t.closest("img, svg, canvas, a")) e.preventDefault();
    });
    document.addEventListener("keydown", function (e) {
      if (!(e.ctrlKey || e.metaKey) || e.key.toLowerCase() !== "a") return;
      var t = e.target;
      if (t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.isContentEditable)) return;
      e.preventDefault();
      var sel = window.getSelection();
      if (!sel) return;
      var node = sel.anchorNode;
      var pre = null;
      if (node) {
        pre = (node.nodeType === 1 ? node : node.parentElement);
        if (pre) pre = pre.closest("pre, code");
      }
      if (pre) {
        var r = document.createRange();
        r.selectNodeContents(pre.tagName === "CODE" && pre.parentElement && pre.parentElement.tagName === "PRE" ? pre.parentElement : pre);
        sel.removeAllRanges();
        sel.addRange(r);
      } else {
        sel.removeAllRanges();
      }
    });
  }

  function ready() {
    applyTheme(root.dataset.effective || "light");
    initThemeToggle();
    initTopbar();
    initRail();
    initInputGuards();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", ready);
  } else {
    ready();
  }

  window.MOONEVAL = {
    theme: function () { return root.dataset.effective; }
  };
})();

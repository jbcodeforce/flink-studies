/* Landing page tiles: double click anywhere on a tile follows its "Explore" link.
   One delegated listener on the document, so it survives instant navigation. */
document.addEventListener("dblclick", function (event) {
  var tile = event.target.closest(".sh-tiles li");
  if (!tile) {
    return;
  }
  var link = tile.querySelector("a[href]");
  if (link) {
    link.click();
  }
});
/* Header toggle: show/hide the right-hand table of contents.
   State is stored on <html> (kept across instant navigation) and persisted in localStorage. */
(function () {
  var KEY = "sh-toc-hidden";
  var root = document.documentElement;
  var ICON =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M3 9h14V7H3zm0 4h14v-2H3zm0 4h14v-2H3zm16 0h2v-2h-2zm0-10v2h2V7zm0 6h2v-2h-2z"/></svg>';

  function stored() {
    try {
      return localStorage.getItem(KEY) === "1";
    } catch (e) {
      return false;
    }
  }

  function apply(hidden) {
    root.classList.toggle("sh-toc-hidden", hidden);
    var btn = document.getElementById("sh-toc-toggle");
    if (btn) {
      btn.setAttribute("aria-pressed", hidden ? "true" : "false");
      btn.title = hidden ? "Show table of contents" : "Hide table of contents";
    }
  }

  function install() {
    if (document.getElementById("sh-toc-toggle")) {
      return;
    }
    var inner = document.querySelector(".md-header__inner");
    if (!inner) {
      return;
    }
    var btn = document.createElement("button");
    btn.id = "sh-toc-toggle";
    btn.type = "button";
    btn.className = "md-header__button md-icon";
    btn.setAttribute("aria-label", "Toggle table of contents");
    btn.innerHTML = ICON;
    btn.addEventListener("click", function () {
      var hidden = !root.classList.contains("sh-toc-hidden");
      try {
        localStorage.setItem(KEY, hidden ? "1" : "0");
      } catch (e) {}
      apply(hidden);
    });
    var source = inner.querySelector(".md-header__source");
    inner.insertBefore(btn, source || null);
    apply(stored());
  }

  apply(stored());
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", install);
  } else {
    install();
  }
  if (window.document$) {
    window.document$.subscribe(install);
  }
})();


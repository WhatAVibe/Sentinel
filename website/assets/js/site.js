/* Sentinel website: small, dependency-free interactions. */
(function () {
  "use strict";

  function $(sel, root) {
    return (root || document).querySelector(sel);
  }

  function $all(sel, root) {
    return Array.prototype.slice.call((root || document).querySelectorAll(sel));
  }

  /* Header background after scroll */

  (function headerScroll() {
    var head = $(".site-head");
    if (!head) return;
    function update() {
      head.classList.toggle("is-scrolled", window.scrollY > 8);
    }
    update();
    window.addEventListener("scroll", update, { passive: true });
  })();

  /* Mobile navigation */

  (function mobileNav() {
    var head = $(".site-head");
    var button = $("#menuBtn");
    var panel = $("#mobileNav");
    if (!head || !button || !panel) return;

    function setMenu(open) {
      panel.hidden = !open;
      button.setAttribute("aria-expanded", open ? "true" : "false");
      head.classList.toggle("is-open", open);
    }

    button.addEventListener("click", function () {
      setMenu(panel.hidden);
    });

    $all("a", panel).forEach(function (link) {
      link.addEventListener("click", function () {
        setMenu(false);
      });
    });

    document.addEventListener("keydown", function (event) {
      if (event.key === "Escape" && !panel.hidden) {
        setMenu(false);
        button.focus();
      }
    });

    window.addEventListener("resize", function () {
      if (window.innerWidth > 920 && !panel.hidden) setMenu(false);
    });
  })();

  /* Docs sidebar on mobile */

  (function docsMenu() {
    var button = $("#docsMenuBtn");
    var side = $("#docsSide");
    if (!button || !side) return;

    button.addEventListener("click", function () {
      var open = side.classList.toggle("is-open");
      button.setAttribute("aria-expanded", open ? "true" : "false");
    });
  })();

  /* Copy buttons for code blocks */

  (function copyButtons() {
    $all("[data-copy]").forEach(function (button) {
      button.addEventListener("click", function () {
        var block = button.closest(".code");
        var pre = block ? block.querySelector("pre") : null;
        if (!pre) return;
        var text = pre.textContent;
        var old = button.textContent;

        function done(ok) {
          button.textContent = ok ? "Copied" : "Failed";
          window.setTimeout(function () {
            button.textContent = old;
          }, 1500);
        }

        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).then(function () {
            done(true);
          }).catch(function () {
            done(false);
          });
          return;
        }

        var area = document.createElement("textarea");
        area.value = text;
        area.setAttribute("readonly", "");
        area.style.position = "fixed";
        area.style.opacity = "0";
        document.body.appendChild(area);
        area.select();
        var ok = false;
        try {
          ok = document.execCommand("copy");
        } catch (err) {
          ok = false;
        }
        document.body.removeChild(area);
        done(ok);
      });
    });
  })();

  /* Live relay health, same-origin proxy on the landing domain */

  (function relayStatus() {
    var nodes = $all("[data-relay-status]");
    if (!nodes.length) return;

    function set(state, text) {
      nodes.forEach(function (node) {
        node.classList.remove("is-ok", "is-bad");
        if (state) node.classList.add(state);
        node.textContent = text;
      });
    }

    set("", "Checking relay");

    fetch("/relay-health", { cache: "no-store", headers: { Accept: "application/json" } })
      .then(function (response) {
        if (!response.ok) throw new Error("relay " + response.status);
        return response.json();
      })
      .then(function (data) {
        var version = data && data.version ? " / v" + data.version : "";
        set("is-ok", "Relay online" + version);
      })
      .catch(function () {
        set("is-bad", "Relay unreachable");
      });
  })();

  /* Docs search */

  (function docsSearch() {
    var input = $("#docsSearch");
    if (!input) return;
    var cards = $all(".doc-card");
    input.addEventListener("input", function () {
      var query = input.value.trim().toLowerCase();
      cards.forEach(function (card) {
        card.hidden = query !== "" && card.textContent.toLowerCase().indexOf(query) === -1;
      });
    });
  })();
})();

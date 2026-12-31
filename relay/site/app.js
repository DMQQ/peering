/* Peering — the site's behaviour.
 *
 * Three small things and nothing else: the menu on a narrow screen, the hairline that appears
 * under the bar once the page has moved, and the arrival of each section. All of it is optional —
 * the page reads and works with this file missing, which is the only condition under which a
 * script belongs on a page whose job is to be read.
 */

(function () {
  "use strict";

  var reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* The bar's hairline. There is no border until the page has moved, so the top of the document
     does not have a line across it that means nothing yet. */
  var bar = document.getElementById("bar");
  function onScroll() {
    if (bar) bar.classList.toggle("scrolled", window.scrollY > 8);
  }
  window.addEventListener("scroll", onScroll, { passive: true });
  onScroll();

  /* The menu, on screens too narrow for the links to fit. */
  var menu = document.getElementById("menu");
  var nav = document.getElementById("nav");
  if (menu && nav) {
    function setMenu(open) {
      nav.classList.toggle("open", open);
      if (bar) bar.classList.toggle("menu-open", open);
      menu.setAttribute("aria-expanded", open ? "true" : "false");
    }

    menu.addEventListener("click", function () {
      setMenu(!nav.classList.contains("open"));
    });

    // Tapping a link is a request to go somewhere, and the menu it was tapped in is not that
    // place. Closing it here rather than on scroll means a link that lands mid-page does not
    // leave a panel open over the section it just moved to.
    nav.addEventListener("click", function (event) {
      if (event.target.tagName === "A") setMenu(false);
    });

    document.addEventListener("keydown", function (event) {
      if (event.key === "Escape" && nav.classList.contains("open")) {
        setMenu(false);
        menu.focus();
      }
    });
  }

  /* The shine that runs round a card's edge while it is under the pointer.

     The stylesheet can turn it, but it cannot decide the two things that make it read as light
     rather than as a decoration switching on, and both of them are questions only this file can
     answer.

     **Where it starts.** A card's shine used to begin at the top of the ring every time, because
     `0deg` is where a conic gradient begins and nothing knew any better. It begins at the point on
     the edge the pointer crossed instead, which is where a reader who has just moved onto the card
     is already looking: the light comes out from under the cursor and travels on from there.

     **When it stops.** On the way out, the sweep in flight finishes. Cutting it the moment the
     pointer leaves is what makes it a hover state rather than an event, and the cut is the more
     obvious of the two because the wedge is halfway round an edge at the time. So the turn ends at
     the end of a lap: the animation is `infinite` and this file ends it on an iteration boundary,
     where the wedge is back where it started and stopping is not a jump. */
  if (!reduced) {
    document.querySelectorAll(".card").forEach(function (card) {
      card.addEventListener("pointerenter", function (event) {
        var box = card.getBoundingClientRect();
        /* The gradient's own origin, which is twelve o'clock going clockwise, so the angle is
           measured from straight up rather than from the x axis, and `atan2` takes its arguments
           in the order that means. */
        var crossed = Math.atan2(
          event.clientX - (box.left + box.width / 2),
          box.top + box.height / 2 - event.clientY
        ) / (Math.PI * 2);

        /* Backed off by the length of the gradient's own tail, so the bright leading edge of the
           wedge lands under the cursor rather than the transparent four tenths behind it. */
        card.style.setProperty("--shine", (((crossed - 0.995) % 1) + 1) % 1 + "turn");

        /* A second entry while a turn is still in flight starts a new one from the new edge. The
           class has to come off and the style be read again in between, or the re-add is the same
           animation carrying on rather than a new one, which is why the width is asked for, and
           why it is only asked for in this case. */
        if (card.classList.contains("is-shining")) {
          card.classList.remove("is-shining");
          void card.offsetWidth;
        }
        card.classList.add("is-shining", "is-lit");
      });

      /* Only the light goes out here, and only when there is nothing left to finish. A sweep still
         running keeps the card lit until its lap is done. */
      card.addEventListener("pointerleave", function () {
        if (!card.classList.contains("is-shining")) card.classList.remove("is-lit");
      });

      card.addEventListener("animationiteration", function (event) {
        if (event.target !== card || event.pseudoElement !== "::after") return;
        if (card.matches(":hover")) return;
        card.classList.remove("is-shining", "is-lit");
      });
    });
  }

  /* Each section rising as it is reached. Staggered within a section so a row of cards arrives
     in the order it is read rather than all at once, which is the same reason the app's own
     screens stagger. */
  var targets = document.querySelectorAll(".section-lede, .card, .platform, .steps-large .step, .routes li > *, .privacy-notes > div, .plan-card > *, .faq details, .faq-phone, .feature-card picture, .feature-card h3, .feature-card li");

  targets.forEach(function (node, index) {
    node.classList.add("reveal");
    // The stagger is per row, not per page: the index within the section it belongs to, so a
    // section eight rows down the page does not wait two seconds to begin.
    var siblings = node.parentElement ? node.parentElement.children : [];
    var position = Array.prototype.indexOf.call(siblings, node);
    node.style.transitionDelay = Math.min(position, 7) * (node.classList.contains("step") ? 0.16 : 0.1) + "s";
    // Left in place, the delay would hold back every later transition on the same element.
    node.addEventListener("transitionend", function (event) {
      if (event.target === node && event.propertyName === "transform") node.style.transitionDelay = "";
    });
  });

  var headings = reduced ? [] : Array.prototype.slice.call(document.querySelectorAll(".hero h1, .section h2"));
  headings.forEach(function (heading) {
    var turn = 0;
    var walker = document.createTreeWalker(heading, NodeFilter.SHOW_TEXT);
    var texts = [];
    while (walker.nextNode()) texts.push(walker.currentNode);
    texts.forEach(function (text) {
      var pieces = document.createDocumentFragment();
      text.nodeValue.split(/(\s+)/).forEach(function (piece) {
        if (!piece.trim()) { pieces.append(piece); return; }
        var word = document.createElement("span");
        word.className = "word";
        word.textContent = piece;
        word.style.setProperty("--turn", turn++);
        pieces.append(word);
      });
      text.replaceWith(pieces);
    });
    heading.classList.add("words");
  });

  if (reduced || !("IntersectionObserver" in window)) {
    headings.forEach(function (heading) { heading.classList.add("in"); });
    targets.forEach(function (node) { node.classList.add("in"); });
    return;
  }

  var observer = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      entry.target.classList.add("in");
      observer.unobserve(entry.target);
    });
  }, { rootMargin: "0px 0px -4% 0px", threshold: 0.04 });

  headings.forEach(function (heading) { observer.observe(heading); });
  targets.forEach(function (node) { observer.observe(node); });

  /* Which section the reader is in, marked in the bar. */
  var links = Array.prototype.slice.call(document.querySelectorAll(".nav a[href^='#']"));
  var sections = links
    .map(function (link) { return document.querySelector(link.getAttribute("href")); })
    .filter(Boolean);

  if (!sections.length) return;

  var spy = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      links.forEach(function (link) {
        var current = link.getAttribute("href") === "#" + entry.target.id;
        if (current) link.setAttribute("aria-current", "true");
        else link.removeAttribute("aria-current");
      });
    });
  }, { rootMargin: "-45% 0px -50% 0px" });

  sections.forEach(function (section) { spy.observe(section); });
})();

/* The setup page's copy button: copies the prompt beside it, and says so for a moment. */
(function () {
  "use strict";

  var button = document.getElementById("copy-prompt");
  var prompt = document.getElementById("ai-prompt");
  if (!button || !prompt || !navigator.clipboard) return;

  var label = button.textContent;
  button.addEventListener("click", function () {
    navigator.clipboard.writeText(prompt.textContent.trim()).then(function () {
      button.textContent = button.getAttribute("data-copied");
      setTimeout(function () { button.textContent = label; }, 1600);
    });
  });
})();

/* The films: each plays only while it is on screen, and stays paused once a person has paused it.
   Without this file the hero still plays and the demo has the browser's own controls. */
(function () {
  "use strict";

  var reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  // Returns a function that plays the film again, for when its source has changed. Pass true to
  // leave a paused film paused.
  function film(box, onVisible) {
    function playing() { return box.querySelector("video:not(.is-off)"); }
    var video = playing();
    var controls = box.querySelector(".player-controls");
    var toggle = controls.querySelector("[data-toggle]");
    var wanted = !reduced;
    var visible = false;

    video.removeAttribute("controls");
    if (reduced) { video.removeAttribute("autoplay"); video.pause(); }
    controls.classList.add("is-ready");

    function settle() {
      if (wanted && visible) playing().play().catch(function () {});
      else playing().pause();
      toggle.classList.toggle("is-paused", !wanted);
      toggle.setAttribute("aria-label", toggle.getAttribute(wanted ? "data-pause" : "data-play"));
    }

    toggle.addEventListener("click", function () { wanted = !wanted; settle(); });

    if ("IntersectionObserver" in window) {
      new IntersectionObserver(function (entries) {
        visible = entries[entries.length - 1].isIntersecting;
        if (visible && onVisible) onVisible();
        settle();
      }, { threshold: 0.3 }).observe(box);
    } else {
      visible = true;
    }
    settle();

    return function (keepPause) { wanted = wanted || !keepPause; settle(); };
  }

  var hero = document.querySelector("[data-player]");
  if (hero) reel(hero, film(hero));

  // The hero's films, one after another. Each is fetched only while the one before it plays.
  function reel(box, replay) {
    var front = box.querySelector("video");
    var names = front.getAttribute("data-films").split(" ");
    var small = window.matchMedia("(max-width: 700px)").matches ? "-small" : "";
    var shown = 0;
    var turn = 0;
    var back = front.cloneNode(false);

    back.className = "is-next is-off";
    ["autoplay", "loop", "poster"].forEach(function (name) { back.removeAttribute(name); });
    back.muted = true;
    back.setAttribute("aria-hidden", "true");
    front.after(back);

    function load(index) {
      var address = "/media/v2/clips/" + names[index] + small + ".mp4";
      if (back.getAttribute("src") !== address) back.src = address;
    }

    function show(index, keepPause) {
      var next = (index + names.length) % names.length;
      var mine = ++turn;
      load(next);

      function swap() {
        if (mine !== turn) return;
        var leaving = front;
        front = back;
        back = leaving;
        shown = next;
        mark();
        front.currentTime = 0;
        front.classList.remove("is-off");
        front.removeAttribute("aria-hidden");
        back.classList.add("is-off");
        back.setAttribute("aria-hidden", "true");
        back.pause();
        replay(keepPause);
        // After the fade, because the film that is leaving is still on screen until then.
        setTimeout(function () { if (mine === turn && !reduced) load((shown + 1) % names.length); }, 900);
      }

      if (back.readyState >= 3) swap();
      else back.addEventListener("canplay", swap, { once: true });
    }

    [front, back].forEach(function (video) {
      video.loop = false;
      video.removeAttribute("autoplay");
      video.addEventListener("ended", function () { if (video === front) show(shown + 1, true); });
      video.addEventListener("error", function () { if (video === back) { turn += 1; front.loop = true; front.play().catch(function () {}); } });
    });
    front.addEventListener("playing", function () { if (shown === 0) load(1); }, { once: true });

    var dots = Array.prototype.slice.call(box.querySelectorAll("[data-film]"));
    var name = box.querySelector(".reel-name");
    function mark() {
      dots.forEach(function (dot, index) {
        if (index === shown) dot.setAttribute("aria-current", "true");
        else dot.removeAttribute("aria-current");
        dot.style.removeProperty("--played");
      });
      name.textContent = dots[shown].getAttribute("aria-label");
    }
    [front, back].forEach(function (video) {
      video.addEventListener("timeupdate", function () {
        if (video === front && video.duration) dots[shown].style.setProperty("--played", (video.currentTime / video.duration).toFixed(3));
      });
    });
    dots.forEach(function (dot, index) {
      dot.addEventListener("click", function () { if (index !== shown) show(index); else replay(); });
    });
  }

  var root = document.querySelector("[data-demo]");
  if (!root) return;

  var stage = root.querySelector(".demo-stage");
  var video = stage.querySelector("video");
  var source = video.querySelector("source");
  var tabs = Array.prototype.slice.call(root.querySelectorAll(".demo-tab"));
  var chosen = 0;
  var resting = null;

  root.classList.add("is-waiting");
  var replay = film(stage, function () { root.classList.remove("is-waiting"); });

  var cover = document.createElement("canvas");
  cover.setAttribute("aria-hidden", "true");
  video.after(cover);

  // Without it a new clip cuts in, by way of its poster.
  function holdLastFrame() {
    if (reduced || video.readyState < 2) return;
    cover.width = video.videoWidth;
    cover.height = video.videoHeight;
    cover.getContext("2d").drawImage(video, 0, 0);
    cover.className = "is-held";
  }

  video.addEventListener("loadeddata", function () {
    if (cover.className === "is-held") cover.className = "is-leaving";
  });

  function choose(index, keepPause) {
    var next = (index + tabs.length) % tabs.length;
    if (next === chosen) { replay(keepPause); return; }
    chosen = next;
    var tab = tabs[chosen];
    holdLastFrame();
    tabs.forEach(function (other) {
      var on = other === tab;
      other.setAttribute("aria-selected", on ? "true" : "false");
      other.tabIndex = on ? 0 : -1;
    });
    stage.setAttribute("aria-labelledby", tab.id);
    video.setAttribute("aria-label", tab.getAttribute("data-label"));
    video.poster = tab.getAttribute("data-poster");
    source.src = tab.getAttribute("data-clip");
    video.load();
    replay(keepPause);

    // On a phone the names are a row that scrolls sideways, so the chosen one is brought into it.
    var list = tab.parentElement;
    if (list.scrollWidth > list.clientWidth) {
      list.scrollTo({ left: tab.offsetLeft - list.offsetLeft - 24, behavior: reduced ? "auto" : "smooth" });
    }
  }

  tabs.forEach(function (tab, index) {
    tab.addEventListener("click", function () { choose(index); });
    // A short rest, so sweeping down the list does not load every clip it passes.
    tab.addEventListener("pointerenter", function (event) {
      if (event.pointerType !== "mouse") return;
      clearTimeout(resting);
      resting = setTimeout(function () { choose(index, true); }, 120);
    });
    tab.addEventListener("pointerleave", function () { clearTimeout(resting); });
    tab.addEventListener("keydown", function (event) {
      var step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[event.key];
      if (!step) return;
      event.preventDefault();
      choose(index + step);
      tabs[chosen].focus();
    });
  });

  stage.querySelectorAll("[data-clip-step]").forEach(function (button) {
    button.addEventListener("click", function () { choose(chosen + Number(button.getAttribute("data-clip-step"))); });
  });
})();

/* The highlight in the bar: under the link being pointed at, else under the section being read. */
(function () {
  "use strict";

  var nav = document.querySelector(".nav");
  if (!nav || !("MutationObserver" in window)) return;

  function place(link) {
    if (link) {
      nav.style.setProperty("--spot-left", link.offsetLeft + "px");
      nav.style.setProperty("--spot-width", link.offsetWidth + "px");
    }
    nav.classList.toggle("has-spot", Boolean(link));
  }
  // A link just pressed keeps the highlight until the page has stopped scrolling to it, or every
  // section passed on the way would take it.
  var pressed = null;
  var arriving = null;
  function rest() { place(pressed || nav.querySelector("[aria-current]")); }
  function arrive() {
    clearTimeout(arriving);
    arriving = setTimeout(function () { pressed = null; if (!nav.matches(":hover")) rest(); }, 200);
  }
  nav.addEventListener("click", function (event) {
    var link = event.target.closest("a[href^='#']");
    if (!link) return;
    pressed = link;
    place(link);
    arrive();
  });
  window.addEventListener("scroll", function () { if (pressed) arrive(); }, { passive: true });


  nav.addEventListener("pointerover", function (event) {
    var link = event.target.closest("a");
    if (link && !pressed) place(link);
  });
  nav.addEventListener("pointerleave", rest);
  nav.addEventListener("focusin", function (event) { place(event.target.closest("a")); });
  nav.addEventListener("focusout", rest);
  window.addEventListener("resize", rest);
  new MutationObserver(function () {
    if (!nav.matches(":hover")) rest();
  }).observe(nav, { subtree: true, attributes: true, attributeFilter: ["aria-current"] });
  rest();
})();

/* An answer opens to its own height. Animated here because Safari and Firefox cannot transition a
   details element to an automatic height. */
(function () {
  "use strict";

  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches || !Element.prototype.animate) return;

  document.querySelectorAll(".faq details").forEach(function (item) {
    var question = item.querySelector("summary");
    var running = null;

    question.addEventListener("click", function (event) {
      event.preventDefault();
      var opening = !item.open || item.classList.contains("is-closing");
      var from = item.offsetHeight;
      if (running) running.cancel();
      item.classList.toggle("is-closing", !opening);
      item.open = true;

      var border = item.offsetHeight - item.clientHeight;
      var to = opening ? item.offsetHeight : question.offsetHeight + border;
      running = item.animate({ height: [from + "px", to + "px"] }, { duration: 380, easing: "cubic-bezier(0.23, 1, 0.32, 1)" });
      running.onfinish = function () {
        running = null;
        if (opening) return;
        item.open = false;
        item.classList.remove("is-closing");
      };
    });
  });
})();

/* What the relay has of the line passing through it: characters that never settle into anything. */
(function () {
  "use strict";

  var cipher = document.querySelector("[data-cipher]");
  if (!cipher || !("IntersectionObserver" in window)) return;
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  var alphabet = "abcdefghkmnpqrstuvwxyzABCDEFGHKMNPQRSTUVWXYZ23456789#$%&*+=?";
  var timer = null;

  function scramble() {
    var letters = cipher.textContent.split("");
    for (var i = 0; i < 3; i += 1) {
      letters[Math.floor(Math.random() * letters.length)] = alphabet[Math.floor(Math.random() * alphabet.length)];
    }
    cipher.textContent = letters.join("");
  }

  new IntersectionObserver(function (entries) {
    clearInterval(timer);
    if (entries[entries.length - 1].isIntersecting) timer = setInterval(scramble, 110);
  }).observe(cipher);
})();

/* The iPhone's stick drives the pointer on both screens, and the relay between them shows noise.
   Until somebody takes hold of it, it moves on its own. */
(function () {
  "use strict";

  var root = document.querySelector("[data-relayed]");
  if (!root || !("IntersectionObserver" in window)) return;

  var stick = root.querySelector(".stick");
  var canvas = root.querySelector("canvas");
  var noise = canvas.getContext("2d");
  var reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var pointer = { x: 0.5, y: 0.45 };
  var push = { x: 0, y: 0 };
  var holding = false;
  var touched = false;
  var visible = false;
  var last = 0;
  var lastNoise = 0;

  function limit(value, low, high) { return Math.min(high, Math.max(low, value)); }

  function drawPointer() {
    root.style.setProperty("--pointer-x", pointer.x.toFixed(4));
    root.style.setProperty("--pointer-y", pointer.y.toFixed(4));
  }

  function drawNoise() {
    for (var x = 0; x < canvas.width; x += 1) {
      for (var y = 0; y < canvas.height; y += 1) {
        noise.fillStyle = Math.random() < 0.05 ? "#0a84ff" : "hsl(240 4% " + (8 + Math.random() * 52) + "%)";
        noise.fillRect(x, y, 1, 1);
      }
    }
  }

  function lean(x, y) {
    var length = Math.max(1, Math.hypot(x, y));
    push.x = x / length;
    push.y = y / length;
    var reach = stick.offsetWidth * 0.17;
    stick.style.setProperty("--stick-x", push.x * reach + "px");
    stick.style.setProperty("--stick-y", push.y * reach + "px");
  }

  function frame(now) {
    if (!visible) return;
    var seconds = Math.min(0.05, (now - last) / 1000);
    last = now;
    if (!touched && !reduced) {
      // A closed path, because steering by the stick alone drifts into an edge and stays there.
      pointer.x = 0.5 + 0.3 * Math.sin(now / 1100);
      pointer.y = 0.48 + 0.26 * Math.sin(now / 760);
      lean(Math.cos(now / 1100) * 0.7, Math.cos(now / 760) * 0.7);
    } else {
      pointer.x = limit(pointer.x + push.x * seconds * 0.55, 0.01, 0.97);
      pointer.y = limit(pointer.y + push.y * seconds * 0.8, 0.01, 0.96);
    }
    drawPointer();
    if (!reduced && now - lastNoise > (holding ? 60 : 140)) { lastNoise = now; drawNoise(); }
    window.requestAnimationFrame(frame);
  }

  function follow(event) {
    var box = stick.getBoundingClientRect();
    lean((event.clientX - box.left - box.width / 2) / (box.width * 0.3), (event.clientY - box.top - box.height / 2) / (box.height * 0.3));
  }

  function release() { holding = false; lean(0, 0); }

  stick.addEventListener("pointerdown", function (event) {
    touched = true;
    holding = true;
    stick.setPointerCapture(event.pointerId);
    follow(event);
  });
  stick.addEventListener("pointermove", function (event) { if (holding) follow(event); });
  stick.addEventListener("pointerup", release);
  stick.addEventListener("pointercancel", release);

  stick.addEventListener("click", function () {
    root.classList.remove("is-clicking");
    void root.offsetWidth;
    root.classList.add("is-clicking");
  });
  stick.addEventListener("keydown", function (event) {
    var way = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[event.key];
    if (!way) return;
    event.preventDefault();
    touched = true;
    lean(way[0], way[1]);
  });
  stick.addEventListener("keyup", function () { lean(0, 0); });
  stick.addEventListener("blur", release);

  drawNoise();
  drawPointer();
  new IntersectionObserver(function (entries) {
    var was = visible;
    visible = entries[entries.length - 1].isIntersecting;
    if (visible && !was) { last = performance.now(); window.requestAnimationFrame(frame); }
  }).observe(root);
})();

/* The photo carousel moves only by hand: a swipe or a wheel, or the buttons a picture at a time. */
(function () {
  "use strict";

  var root = document.querySelector("[data-carousel]");
  if (!root) return;

  var track = root.querySelector(".carousel-track");
  var buttons = Array.prototype.slice.call(root.querySelectorAll("[data-step]"));

  var slides = Array.prototype.slice.call(track.children);
  var goal = null;
  var waiting = 0;

  function middle(slide) { return slide.offsetLeft - track.offsetLeft + slide.offsetWidth / 2 - track.clientWidth / 2; }
  function nearest() {
    var best = 0;
    slides.forEach(function (slide, index) {
      if (Math.abs(middle(slide) - track.scrollLeft) < Math.abs(middle(slides[best]) - track.scrollLeft)) best = index;
    });
    return best;
  }

  function update() {
    waiting = 0;
    var end = track.scrollWidth - track.clientWidth - 2;
    buttons[0].disabled = track.scrollLeft <= 2;
    buttons[1].disabled = track.scrollLeft >= end;
  }

  // Counted from the slide already being travelled to, so quick presses land on a slide and are not
  // pulled back by the snapping.
  buttons.forEach(function (button) {
    button.addEventListener("click", function () {
      var from = goal === null ? nearest() : goal;
      goal = Math.max(0, Math.min(slides.length - 1, from + Number(button.getAttribute("data-step"))));
      track.scrollTo({ left: middle(slides[goal]), behavior: "smooth" });
    });
  });

  var settled = null;
  track.addEventListener("scroll", function () {
    if (!waiting) waiting = requestAnimationFrame(update);
    clearTimeout(settled);
    settled = setTimeout(function () { goal = null; }, 160);
  }, { passive: true });
  window.addEventListener("resize", update);

  // Fetched and decoded a little before the reader gets here, not while the photos slide in.
  if ("IntersectionObserver" in window) {
    var ahead = new IntersectionObserver(function (entries) {
      if (!entries[entries.length - 1].isIntersecting) return;
      ahead.disconnect();
      track.querySelectorAll("img").forEach(function (image) {
        image.loading = "eager";
        if (image.decode) image.decode().catch(function () {});
      });
    }, { rootMargin: "1200px 0px" });
    ahead.observe(track);
  }
  update();
})();

/* The pear that points, and pictures that stay put when one is dragged by accident. */
(function () {
  "use strict";

  document.addEventListener("dragstart", function (event) {
    if (event.target.nodeName === "IMG") event.preventDefault();
  });

  if (!window.matchMedia("(hover: hover) and (pointer: fine)").matches) return;
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  var pear = document.createElement("div");
  var shape = '<svg viewBox="0 0 214 330"><path transform="translate(0 330) scale(1 -1)" d="M76 317 c-8 -6 -8 -13 -2 -18 10 -6 17 -16 20 -28 l2 -5 -6 -1 c-22 -6 -34 -23 -37 -52 -3 -21 -6 -29 -21 -50 -60 -83 -2 -166 103 -148 41 6 68 33 72 73 3 27 -5 51 -28 81 -12 16 -15 22 -18 43 -5 32 -17 49 -38 53 -4 1 -5 2 -6 4 -6 31 -29 58 -41 48z"/></svg>';
  pear.className = "pear";
  pear.setAttribute("aria-hidden", "true");
  pear.innerHTML = shape + shape;
  document.body.append(pear);

  // The body is towed by the stem: a point this far behind only ever moves toward the head, so the
  // pear turns through a curve and keeps its heading when the mouse stops.
  var LENGTH = 36;
  // The drawn stem leans, and this stands it in line with the body.
  var LEAN = 9;
  var at = null;
  var tail = null;
  var heading = -30;
  var angle = heading;
  var last = 0;
  var frame = 0;

  function draw() {
    pear.style.transform = "translate(" + at.x + "px," + at.y + "px) rotate(" + (angle + LEAN).toFixed(1) + "deg)";
  }

  function tow() {
    var x = at.x - tail.x;
    var y = at.y - tail.y;
    var distance = Math.hypot(x, y);
    if (distance < 0.01) return;
    heading = Math.atan2(x, -y) * 180 / Math.PI;
    tail = { x: at.x - x / distance * LENGTH, y: at.y - y / distance * LENGTH };
  }

  function turn(now) {
    var elapsed = Math.min(now - last, 32);
    last = now;
    // The short way round, so crossing from 179 to -179 degrees is not a full spin.
    var rest = ((heading - angle) % 360 + 540) % 360 - 180;
    angle += rest * (1 - Math.exp(-elapsed / 45));
    draw();
    frame = Math.abs(rest) > 0.2 ? requestAnimationFrame(turn) : 0;
  }

  document.addEventListener("pointermove", function (event) {
    if (event.pointerType !== "mouse") return;
    at = { x: event.clientX, y: event.clientY };
    if (!tail) {
      var start = heading * Math.PI / 180;
      tail = { x: at.x - Math.sin(start) * LENGTH, y: at.y + Math.cos(start) * LENGTH };
    }
    tow();
    document.documentElement.classList.add("has-pear");
    pear.classList.add("is-here");
    pear.classList.toggle("is-over", Boolean(event.target.closest && event.target.closest("a, button, summary")));
    draw();
    if (!frame) { last = performance.now(); frame = requestAnimationFrame(turn); }
  }, { passive: true });
  // Scrolling moves the page under a pointer that has not moved.
  window.addEventListener("scroll", function () {
    if (!at) return;
    var under = document.elementFromPoint(at.x, at.y);
    pear.classList.toggle("is-over", Boolean(under && under.closest("a, button, summary")));
  }, { passive: true });
  document.documentElement.addEventListener("pointerleave", function () { pear.classList.remove("is-here"); });
  document.addEventListener("pointerdown", function () { pear.classList.add("is-down"); });
  ["pointerup", "pointercancel"].forEach(function (name) {
    document.addEventListener(name, function () { pear.classList.remove("is-down"); });
  });
})();

/* The trackpad's dots from the app, behind the page: they swell around the pointer and along the
   path it took, and a press sends a ring through them. Sizes follow RemoteDockDotField.swift. */
(function () {
  "use strict";

  if (!window.matchMedia("(hover: hover) and (pointer: fine)").matches) return;
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  var SPACING = 18;
  var REACH = 150;
  var LINGER = 650;
  var RIPPLE = 800;
  var RIPPLE_SPEED = 0.42;
  var REST = 1400;

  var canvas = document.createElement("canvas");
  var pen = canvas.getContext("2d");
  canvas.className = "dots";
  canvas.setAttribute("aria-hidden", "true");
  document.body.prepend(canvas);

  var trail = [];
  var ripple = null;
  var here = null;
  var moved = 0;
  var frame = 0;

  function size() {
    var density = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = document.documentElement.clientWidth * density;
    canvas.height = window.innerHeight * density;
    pen.setTransform(density, 0, 0, density, 0, 0);
    pen.fillStyle = "#fff";
  }

  // Where something stands in the window: each line of text, and each picture, card and control. The
  // dots keep clear of all of it, since anything translucent would show them through.
  var solid = [];
  var measured = 0;
  var CLEAR = 10;
  var boxes = ".bar, .hero, .bleed, picture, video, canvas:not(.dots), .platform, .phone, .carousel-track figure, .btn, button, .relayed .laptop, .relayed-view, .feature-tag, .foot-brand";
  function measure(now) {
    if (now - measured < 120) return;
    measured = now;
    solid = [];
    function add(box) {
      if (box.width && box.bottom > 0 && box.top < window.innerHeight) solid.push(box);
    }
    document.querySelectorAll(boxes).forEach(function (node) { add(node.getBoundingClientRect()); });
    var range = document.createRange();
    document.querySelectorAll("main > .section > .wrap, .foot").forEach(function (block) {
      var around = block.getBoundingClientRect();
      if (around.bottom < 0 || around.top > window.innerHeight) return;
      var walker = document.createTreeWalker(block, NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) {
        if (!walker.currentNode.nodeValue.trim()) continue;
        range.selectNodeContents(walker.currentNode);
        Array.prototype.forEach.call(range.getClientRects(), add);
      }
    });
  }
  function room(x, y) {
    var nearest = 40;
    for (var i = 0; i < solid.length; i++) {
      var box = solid[i];
      var gap = Math.hypot(Math.max(box.left - x, 0, x - box.right), Math.max(box.top - y, 0, y - box.bottom));
      if (gap < nearest) nearest = gap;
      if (nearest <= CLEAR) return 0;
    }
    return (nearest - CLEAR) / (40 - CLEAR);
  }

  function falloff(distance, width) {
    if (distance >= width) return 0;
    var t = 1 - distance / width;
    return t * t * (3 - 2 * t);
  }

  function draw(now) {
    frame = 0;
    pen.clearRect(0, 0, canvas.width, canvas.height);

    var sources = trail.map(function (point) {
      return { x: point.x, y: point.y, strength: 1 - (now - point.time) / LINGER };
    }).filter(function (point) { return point.strength > 0; });
    trail = trail.filter(function (point) { return now - point.time < LINGER; });
    var resting = Math.max(0, 1 - Math.max(0, now - moved - REST) / 600);
    if (here && resting > 0) sources.push({ x: here.x, y: here.y, strength: resting });

    var age = ripple ? now - ripple.time : RIPPLE;
    if (age >= RIPPLE) ripple = null;
    if (!sources.length && !ripple) return;
    measure(now);

    var left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
    function include(x, y, reach) {
      left = Math.min(left, x - reach); right = Math.max(right, x + reach);
      top = Math.min(top, y - reach); bottom = Math.max(bottom, y + reach);
    }
    sources.forEach(function (point) { include(point.x, point.y, REACH); });
    if (ripple) include(ripple.x, ripple.y, age * RIPPLE_SPEED + 26);

    // The field belongs to the page, so it scrolls with it.
    var shift = -(window.scrollY % SPACING);
    var firstX = Math.max(0, Math.floor(left / SPACING)) * SPACING + SPACING / 2;
    var firstY = Math.max(0, Math.floor((top - shift) / SPACING)) * SPACING + SPACING / 2 + shift;
    for (var y = firstY; y < Math.min(bottom, window.innerHeight); y += SPACING) {
      for (var x = firstX; x < Math.min(right, window.innerWidth); x += SPACING) {
        var lift = 0;
        for (var i = 0; i < sources.length; i++) {
          lift = Math.max(lift, falloff(Math.hypot(x - sources[i].x, y - sources[i].y), REACH) * sources[i].strength);
        }
        if (ripple) {
          var ring = Math.abs(Math.hypot(x - ripple.x, y - ripple.y) - age * RIPPLE_SPEED);
          lift = Math.max(lift, falloff(ring, 26) * (1 - age / RIPPLE) * 0.8);
        }
        if (lift < 0.02) continue;
        lift *= room(x, y);
        if (lift < 0.02) continue;
        pen.globalAlpha = lift * 0.5;
        pen.beginPath();
        pen.arc(x, y, 0.8 + lift * 2.2, 0, Math.PI * 2);
        pen.fill();
      }
    }
    wake();
  }

  function wake() { if (!frame) frame = requestAnimationFrame(draw); }

  document.addEventListener("pointermove", function (event) {
    if (event.pointerType !== "mouse") return;
    var now = performance.now();
    var last = trail[trail.length - 1];
    if (!last || Math.hypot(event.clientX - last.x, event.clientY - last.y) > 40) {
      trail.push({ x: event.clientX, y: event.clientY, time: now });
      if (trail.length > 14) trail.shift();
    }
    here = { x: event.clientX, y: event.clientY };
    moved = now;
    wake();
  }, { passive: true });
  document.addEventListener("pointerdown", function (event) {
    if (event.pointerType !== "mouse") return;
    ripple = { x: event.clientX, y: event.clientY, time: performance.now() };
    wake();
  });
  document.documentElement.addEventListener("pointerleave", function () { here = null; });
  window.addEventListener("resize", size);
  size();

  // A photo leans toward the part of it that is pointed at.
  document.querySelectorAll(".feature-card picture, .carousel-track figure").forEach(function (photo) {
    photo.addEventListener("pointermove", function (event) {
      if (event.pointerType !== "mouse") return;
      var box = photo.getBoundingClientRect();
      photo.style.setProperty("--look-x", ((event.clientX - box.left) / box.width - 0.5).toFixed(3));
      photo.style.setProperty("--look-y", ((event.clientY - box.top) / box.height - 0.5).toFixed(3));
      photo.classList.add("is-looked-at");
    }, { passive: true });
    photo.addEventListener("pointerleave", function () { photo.classList.remove("is-looked-at"); });
  });
})();

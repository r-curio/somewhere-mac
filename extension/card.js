// The card that confirms a save. Design: "Save card" boards, page "Chrome extension", in the Paper
// file "Nen · Midnight", with "Save card, saving and fading away" for the motion and option B for
// adding a tag or note. Everything is built with DOM calls rather than written as HTML or loaded as an
// image, because many sites block those.
(() => {
  if (globalThis.somewhereCard) return;
  globalThis.somewhereCard = true;

  /** How long the card stays once the save is done, shown by the border growing along its top. */
  const VISIBLE_FOR = 3000;
  const FADE = 200;
  /** What a button does under the pointer, and something small arriving. The times are the app's. */
  const PRESS = 100;
  const ARRIVE = 240;
  /** From "Saving" to "Saved": the ensō gives way to the logo and the card makes room for the tag field. */
  const SETTLE = 420;
  const EASE_OUT = "cubic-bezier(0.2, 0.8, 0.2, 1)";
  const MAX_SUGGESTIONS = 5;
  /** A note is saved this long after the last key, and again when the card closes. */
  const NOTE_PAUSE = 1000;
  /** Where "Get Somewhere" goes. The button stays hidden until there is a page to send people to. */
  const DOWNLOAD_URL = null;

  const ICONS = {
    tag: "m16.258 10l-.5 4H19.5c.543.036 1 .428 1 1s-.457.964-1 1h-3.992l-.516 4.124c-.102.535-.549.939-1.116.868s-.9-.572-.868-1.116L13.492 16H9.508l-.516 4.124c-.102.535-.549.939-1.116.868s-.9-.572-.868-1.116L7.492 16H4.5c-.198-.013-.325-.033-.5-.134a1 1 0 0 1-.466-.607c-.176-.656.327-1.217.966-1.259h3.242l.5-4H5c-.198-.013-.325-.033-.5-.134a1 1 0 0 1-.466-.607C3.858 8.603 4.361 8.042 5 8h3.492l.516-4.124c.102-.535.549-.939 1.116-.868s.9.572.868 1.116L10.508 8h3.984l.516-4.124c.102-.535.549-.939 1.116-.868s.9.572.868 1.116L16.508 8H20c.198.013.325.033.5.134c.228.132.398.353.466.607c.176.656-.327 1.217-.966 1.259Zm-6 0l-.5 4h3.984l.5-4Z",
    note: "M8.741 14.966c-.842-.226-.996-1.396-.241-1.832c.175-.101.302-.121.5-.134h3c.451.03.844.288.966.741c.176.656-.327 1.217-.966 1.259H9Zm0-5c-.978-.262-.978-1.67 0-1.932L9 8h6c.451.03.844.288.966.741c.176.656-.327 1.217-.966 1.259H9ZM20 20.057c-.063 1.1-.843 1.88-1.943 1.943H5.943c-.593-.034-1.131-.275-1.508-.745c-.282-.352-.409-.753-.435-1.198V3.943c.034-.593.275-1.131.745-1.508c.352-.282.753-.409 1.198-.435h12.114c1.1.063 1.88.843 1.943 1.943ZM6.006 4.006v15.988h11.988V4.006Z",
    close: "M10.586 12.001L4.929 6.344c-.359-.41-.404-1.01 0-1.414c.404-.405 1.005-.359 1.414 0L12 10.586l5.657-5.656c.409-.359 1.01-.404 1.414 0s.359 1.005 0 1.414l-5.657 5.657l5.657 5.656c.359.41.404 1.011 0 1.415s-1.005.359-1.414 0L12 13.415l-5.657 5.657c-.409.359-1.01.404-1.414 0s-.359-1.005 0-1.414Z",
  };

  const STYLE = `
    :host { all: initial !important; position: fixed !important; top: 16px !important; right: 16px !important; z-index: 2147483647 !important; }
    .stack { display: flex; flex-direction: column; gap: 8px; }
    * { box-sizing: border-box; margin: 0; font: 400 14px/20px "Somewhere Sans", system-ui, sans-serif; color: #161616; }
    .card { position: relative; overflow: hidden; display: flex; flex-direction: column; gap: 12px; width: 320px; max-width: calc(100vw - 32px); padding: 12px; background: #fff;
      border-radius: 10px; box-shadow: 0 12px 32px rgb(18 35 60 / 0.18), 0 1px 3px rgb(18 35 60 / 0.12);
      transition: opacity ${FADE}ms, transform ${FADE}ms; color-scheme: light; }
    .card.hidden { opacity: 0; transform: translateY(-8px); }
    @media (prefers-reduced-motion: reduce) { .card { transition: opacity ${FADE}ms; } .card.hidden { transform: none; } }
    .timer { position: absolute; top: 0; left: 0; width: 100%; height: 3px; background: #12233c; transform: scaleX(0); transform-origin: left; pointer-events: none; }
    .row { display: flex; align-items: center; gap: 12px; }
    .message { justify-content: space-between; padding-left: 4px; min-height: 28px; }
    .words { position: relative; display: flex; flex-direction: column; gap: 2px; flex: 1; min-width: 0; }
    .strong { font-weight: 500; }
    .muted { color: #566377; font-variant-numeric: tabular-nums; }
    .mark { position: relative; width: 24px; height: 24px; flex-shrink: 0; }
    .mark > svg { position: absolute; inset: 0; }
    .logo { overflow: visible; }
    .bookmark { transform-origin: 92px 43px; }
    .eyes { transform-origin: 65px 48px; }
    .leaving { position: absolute; top: 0; left: 0; width: 100%; pointer-events: none; }
    .enso .ink { transform-origin: 14px 14px; animation: enso-flick 1.3s cubic-bezier(0.55, 0.1, 0.35, 0.95) infinite; }
    .enso.closed .ink { animation-play-state: paused; }
    @keyframes enso-flick { to { transform: rotate(360deg); } }
    @keyframes enso-breathe { from { opacity: 1; } to { opacity: 0.35; } }
    @media (prefers-reduced-motion: reduce) {
      .enso .ink { animation: enso-breathe 0.8s ease-in-out infinite alternate; }
      .enso.closed .ink { animation: none; }
    }
    button { all: unset; box-sizing: border-box; cursor: pointer; font: 500 14px/20px "Somewhere Sans", system-ui, sans-serif; color: #161616; }
    .button { display: flex; align-items: center; justify-content: center; gap: 6px; height: 28px; padding: 0 12px; flex-shrink: 0; border: 1px solid #dadada; border-radius: 6px; }
    .button, .square { transition: background-color ${PRESS}ms ease-out, opacity ${PRESS}ms ease-out, transform ${PRESS}ms ease-out; }
    .button:hover, .square:hover { background: #f3f5f8; }
    .button:active { transform: scale(0.97); }
    .square:active { transform: scale(0.9); }
    .button[disabled] { opacity: 0.4; cursor: default; transform: none; }
    .primary { border-color: #12233c; background: #12233c; color: #ffffff; }
    .primary:hover { background: #12233c; opacity: 0.9; }
    .square { display: flex; align-items: center; justify-content: center; width: 36px; height: 36px; flex-shrink: 0; border: 1px solid #dadada; border-radius: 6px; }
    @media (prefers-reduced-motion: reduce) { .button:active, .square:active { transform: none; } }
    button:focus-visible { outline: 2px solid #12233c; outline-offset: 2px; }
    .quick { display: flex; flex-direction: column; gap: 4px; }
    .line { display: flex; align-items: flex-start; gap: 8px; }
    svg { display: block; flex-shrink: 0; }
    .field { display: flex; flex: 1; min-width: 0; min-height: 36px; flex-wrap: wrap; align-items: center; gap: 4px; padding: 3px; border: 1px solid #dadada; border-radius: 6px; cursor: text; transition: border-color ${PRESS}ms ease-out; }
    .field > svg { margin: 0 0 0 9px; }
    .field:focus-within, textarea:focus { border-color: #161616; }
    .chip { position: relative; box-sizing: border-box; display: flex; align-items: center; gap: 6px; max-width: 100%; height: 28px; padding: 0 9px; overflow: hidden; border: 1px solid #dadada; border-radius: 6px; background: #ffffff; font: 500 13px/20px "Somewhere Sans", system-ui, sans-serif; }
    .chip::before { content: "#"; color: #6b778a; }
    .chip span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .chip { transition: border-color ${PRESS}ms ease-out; }
    .chip:hover, .chip:focus-within { border-color: #a9b4c4; }
    .chip button { position: absolute; inset: 0 0 0 auto; display: flex; align-items: center; justify-content: flex-end; width: 38px; padding-right: 7px; background: linear-gradient(to right, #ffffff00, #ffffff 45%); opacity: 0; transition: opacity 0.15s; }
    .chip:hover button, .chip button:focus-visible { opacity: 1; }
    .chip button:focus-visible { outline-offset: -3px; }
    input { all: unset; box-sizing: border-box; flex: 1; min-width: 80px; height: 28px; padding: 0 8px; font: 400 14px/20px "Somewhere Sans", system-ui, sans-serif; color: #161616; }
    textarea { all: unset; box-sizing: border-box; display: block; width: 100%; height: 84px; padding: 7px 11px; overflow-y: auto; white-space: pre-wrap; overflow-wrap: anywhere;
      border: 1px solid #dadada; border-radius: 6px; font: 400 14px/20px "Somewhere Sans", system-ui, sans-serif; color: #161616; }
    ::placeholder { color: #566377; }
    .suggestion { display: block; width: 100%; height: 32px; padding: 6px 12px; border-radius: 6px; font-weight: 400; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .suggestion:hover, .suggestion.on { background: #f3f5f8; }
    .end { display: flex; justify-content: flex-end; }
  `;

  // MARK: - Building blocks

  function el(tag, className, ...children) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    node.append(...children);
    return node;
  }

  function button(label, className, onClick, icon) {
    const node = el("button", className, ...(icon ? [drawIcon(icon, 14)] : []), label);
    node.type = "button";
    node.addEventListener("click", onClick);
    return node;
  }

  const SVG = "http://www.w3.org/2000/svg";

  function drawSVG(tag, attributes, ...children) {
    const node = document.createElementNS(SVG, tag);
    for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
    node.append(...children);
    return node;
  }

  function drawIcon(name, size, colour = "#161616") {
    return drawSVG("svg", { width: size, height: size, viewBox: "0 0 24 24", "aria-hidden": "true" }, drawSVG("path", { fill: colour, d: ICONS[name] }));
  }

  /** Wisp from design/logo/somewhere-mark.svg, inline so the page can't block the image. */
  function drawLogo() {
    return drawSVG(
      "svg",
      { class: "logo", width: 24, height: 24, viewBox: "0 0 120 120", "aria-hidden": "true" },
      drawSVG("path", { class: "bookmark", fill: "#D8402A", d: "M89.2 13.5Q89.8 10.3 93 10.9L110.3 14Q113.4 14.6 112.8 17.7L107.3 47Q107 48.7 105.8 47.1L98.5 37.8L85 46.3Q83 47.6 83.4 45.3Z" }),
      drawSVG("path", { fill: "#1D3557", d: "M7.9 90C16 85.7 21.3 77.6 22.8 62.5C24.9 40.8 40.2 24.6 58.1 24.6C71 24.6 81.8 31.8 86 44.5C90.9 38.2 97.7 39.4 97 45.8C99 49.2 96.2 52.5 93.1 53.8Q92.4 57.1 90.6 59.1C92.8 74.3 89.2 94.1 84.4 100.9C79.4 108.3 71.8 109 65 103.1Q61 99.2 57 103C50.6 109.1 42 110.7 35.5 101.4Q32.7 97.1 27.4 99.4C20.4 102 13.3 101 7.3 93.8Q5.3 91.4 7.9 90Z" }),
      drawSVG("path", { class: "eyes", fill: "#FFF9E9", d: "M60.6 40.2C54.4 36 47.9 42.9 49.5 51.2C50.7 57.7 56 61.2 61 58.3C65.8 55.5 66.6 48.4 63.3 43.1C64.7 50.3 56.6 50.9 56 44.8C55.7 42 57.9 39.4 60.6 40.2Z M75.5 35.2C70.6 32.5 65.6 37.6 66.9 44.1C68.3 51.9 75.1 54.8 79 49.9C81.9 46.3 81.1 40.9 78.4 37.7C81 44.1 73.9 44.9 72.4 39.6C71.7 37 73.1 34.8 75.5 35.2Z" }),
    );
  }

  /** One blink and a hop. Pivot the bookmark at Wisp's hand so it stays in the grip. */
  function celebrate(logo) {
    if (prefersLessMotion()) return;
    const beat = { duration: 760, delay: 140 };
    const frames = (poses) => poses.map((transform, i) => ({
      transform, offset: [0, 0.18, 0.45, 0.71, 1][i], easing: "ease-in-out",
    }));
    logo.animate(frames([
      "none", "translateY(7%) scale(1.09, 0.83)", "translateY(-16%) scale(0.97, 1.07)",
      "translateY(3%) scale(1.05, 0.93)", "none",
    ]), beat);
    logo.querySelector(".bookmark").animate(frames([
      "none", "rotate(14deg)", "rotate(-20deg)", "rotate(7deg)", "none",
    ]), beat);
    logo.querySelector(".eyes").animate([
      { transform: "scaleY(1)" }, { transform: "scaleY(0.08)" }, { transform: "scaleY(1)" },
    ], { duration: 150, delay: beat.delay + 60 });

    const glint = drawSVG("path", { fill: "#D8402A", d: "M0 -15Q2 -2 13 0Q2 2 0 15Q-2 2 -13 0Q-2 -2 0 -15" });
    logo.append(glint);
    glint.animate([
      { transform: "translate(25px, 30px) scale(0)" },
      { transform: "translate(15px, 14px) scale(1)", offset: 0.45 },
      { transform: "translate(8px, 6px) scale(0)" },
    ], { delay: beat.delay + 225, duration: 320, fill: "both" }).finished.then(() => glint.remove(), () => {});
  }

  /** The spinner for every save and download: a brushed circle, thick where the brush lands and thinning
   *  to a dry tail, that keeps turning like a flicked brush, surging then easing off, until Somewhere answers.
   *  Mirrored so the heavy landing leads the clockwise turn. */
  function drawEnso() {
    return drawSVG(
      "svg",
      { class: "enso", width: 24, height: 24, viewBox: "0 0 28 28", "aria-hidden": "true" },
      drawSVG(
        "g",
        { class: "ink", fill: "#12233c" },
        drawSVG(
          "g",
          { transform: "translate(28 0) scale(-1 1)" },
          drawSVG("circle", { cx: 9.94, cy: 5.3, r: 1.9 }),
          drawSVG("path", { d: ENSO }),
        ),
      ),
    );
  }

  const ENSO = "M9.14 3.58L10.54 3.04L12.01 2.69L13.5 2.54L15 2.59L16.48 2.83L17.91 3.27L19.26 3.89L20.52 4.68L21.67 5.63L22.67 6.72L23.52 7.93L24.2 9.24L24.71 10.62L25.02 12.06L25.15 13.51L25.08 14.97L24.82 16.4L24.37 17.78L23.76 19.08L22.97 20.28L22.04 21.37L20.98 22.32L19.81 23.12L18.55 23.76L17.22 24.23L15.85 24.51L14.46 24.61L13.08 24.53L11.72 24.26L10.42 23.83L9.2 23.23L8.07 22.47L7.05 21.58L6.17 20.57L5.42 19.46L4.84 18.27L4.42 17.02L4.17 15.73L4.09 14.43L4.19 13.14L4.69 13.19L4.72 14.4L4.92 15.6L5.27 16.75L5.76 17.84L6.38 18.85L7.13 19.77L7.98 20.57L8.92 21.25L9.94 21.8L11.01 22.21L12.12 22.48L13.25 22.6L14.37 22.57L15.48 22.4L16.55 22.09L17.56 21.64L18.5 21.07L19.36 20.38L20.11 19.6L20.75 18.73L21.27 17.79L21.67 16.79L21.93 15.76L22.05 14.7L22.04 13.65L21.89 12.61L21.6 11.6L21.2 10.64L20.67 9.75L20.04 8.94L19.3 8.21L18.49 7.59L17.6 7.08L16.66 6.69L15.68 6.42L14.67 6.29L13.66 6.28L12.66 6.4L11.68 6.65L10.75 7.02Z";

  const prefersLessMotion = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

  /** Something small joining the rest: it fades in while growing from almost its own size. */
  function arrive(node) {
    const from = prefersLessMotion() ? { opacity: 0 } : { opacity: 0, transform: "scale(0.96)" };
    node.animate([from, { opacity: 1, transform: "none" }], { duration: ARRIVE, easing: EASE_OUT });
  }

  /** Never throws: a page outlives the extension when that is updated or removed. */
  const send = async (message) => {
    try {
      return await chrome.runtime.sendMessage(message);
    } catch {
      return { type: "failed" };
    }
  };

  // MARK: - The stack

  // One card for each save, newest at the bottom, so one never takes the place of another that is
  // still being typed in.
  const cards = new Map();
  /** While a screenshot is taken. */
  let isHidden = false;
  const host = document.createElement("div");
  const root = host.attachShadow({ mode: "closed" });
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(STYLE);
  root.adoptedStyleSheets = [sheet];
  const stack = el("div", "stack");
  root.append(stack);
  // Typing here shouldn't set off the page's own shortcuts.
  for (const type of ["keydown", "keyup", "keypress", "paste", "copy", "cut"]) {
    host.addEventListener(type, (event) => event.stopPropagation());
  }
  addEventListener("pagehide", () => {
    for (const card of cards.values()) {
      card.saveNote();
      card.failed.forEach((change) => card.send(change));
    }
  });

  // MARK: - A card

  class Card {
    constructor(data) {
      this.id = data.id;
      this.sentNote = "";
      /** The last version Somewhere is known to hold, and those sent since. Somewhere leaves the note alone if it holds anything else, written in the app since. */
      this.sentNotes = [""];
      /** Changes shown in the card that Somewhere doesn't have yet: on their way, or failed. */
      this.unsaved = [];
      this.card = el("div", "card hidden");
      this.card.setAttribute("role", "status");
      /** Grows along the top while the card counts down to going. */
      this.countdown = el("div", "timer");
      this.card.addEventListener("keydown", (event) => {
        if (event.key === "Escape") this.close();
      });
      this.card.addEventListener("pointerenter", () => {
        this.isHovered = true;
        this.wait();
      });
      this.card.addEventListener("pointerleave", () => {
        this.isHovered = false;
        this.wait();
      });
      this.card.addEventListener("focusin", () => {
        this.isFocused = true;
        this.wait();
      });
      this.card.addEventListener("focusout", (event) => {
        if (event.relatedTarget && this.card.contains(event.relatedTarget)) return;
        this.isFocused = false;
        this.saveNote();
        this.wait();
      });

      cards.set(this.id, this);
      stack.append(this.card);
      if (!host.isConnected && !isHidden) document.documentElement.append(host);
      this.update(data);
      // Laid out once while hidden, so it fades in.
      this.card.getBoundingClientRect();
      this.card.classList.remove("hidden");
    }

    update(data) {
      this.data = data;
      this.tags = data.tags ?? [];
      this.render();
      this.watch();
      this.wait();
    }

    /** While saving, notices if the extension is stopped, which would leave the card waiting for ever. */
    watch() {
      const isSaving = this.data.state === "saving";
      if (!isSaving) {
        this.connection?.disconnect();
        this.connection = null;
      } else if (!this.connection) {
        try {
          this.connection = chrome.runtime.connect();
          this.connection.onDisconnect.addListener(() => this.update({ ...this.data, state: "failed" }));
        } catch {
          this.data.state = "failed";
          this.render();
        }
      }
    }

    /** Fades away after a while, but never under the pointer, while typing or before the save is done.
     *  The border along the top shows how long is left, and slides back while the card waits. */
    wait() {
      clearTimeout(this.timer);
      if (this.isHovered || this.isFocused || this.failed.length || this.data.state === "saving") {
        this.rewind();
        return;
      }
      // Counts from when the card has settled after "Saving".
      const delay = Math.max(0, (this.settledAt ?? 0) - performance.now());
      this.timer = setTimeout(() => this.close({ isAutomatic: true }), delay + VISIBLE_FOR);
      const bar = this.countdown;
      bar.style.transition = "none";
      bar.style.transform = "scaleX(0)";
      bar.getBoundingClientRect();
      bar.style.transition = `transform ${VISIBLE_FOR}ms linear ${delay}ms`;
      bar.style.transform = "scaleX(1)";
    }

    rewind() {
      const bar = this.countdown;
      const now = getComputedStyle(bar).transform;
      bar.style.transition = "none";
      bar.style.transform = now === "none" ? "scaleX(0)" : now;
      bar.getBoundingClientRect();
      bar.style.transition = `transform 240ms ${EASE_OUT}`;
      bar.style.transform = "scaleX(0)";
    }

    get failed() {
      return this.unsaved.filter((change) => change.hasFailed);
    }

    /** Tries again what failed, and stays open if it still can't be saved. Closing it once more, with
     *  nothing changed since, gives that up. */
    close({ isAutomatic = false } = {}) {
      clearTimeout(this.timer);
      if (!isAutomatic) this.isLeaving = true;
      this.saveNote();
      this.closing ??= this.finish().finally(() => {
        this.closing = null;
        this.isLeaving = false;
      });
      return this.closing;
    }

    async finish() {
      this.failed.forEach((change) => this.send(change));
      while (this.unsaved.some((change) => !change.hasFailed)) await Promise.all(this.unsaved.map((change) => change.sending));
      if (this.failed.length && !this.wasAskedToClose) {
        this.wasAskedToClose = this.isLeaving;
        return;
      }
      // Someone came back to it while the last change was on its way.
      if (!this.isLeaving && (this.isHovered || this.isFocused)) return;
      this.card.classList.add("hidden");
      if (cards.get(this.id) === this) cards.delete(this.id);
      setTimeout(() => {
        this.leaveStack();
        if (!cards.size) host.remove();
      }, FADE);
    }

    /** The cards below move up into the room it leaves. */
    leaveStack() {
      const below = [...stack.children].slice([...stack.children].indexOf(this.card) + 1);
      const tops = below.map((card) => card.getBoundingClientRect().top);
      this.card.remove();
      if (prefersLessMotion()) return;
      below.forEach((card, i) => {
        const moved = tops[i] - card.getBoundingClientRect().top;
        if (moved) card.animate([{ transform: `translateY(${moved}px)` }, { transform: "none" }], { duration: ARRIVE, easing: EASE_OUT });
      });
    }

    /** Makes one change in Somewhere. It takes the place of earlier ones to the same tag, or to the note, so
     *  those aren't tried again if they fail. */
    change(message) {
      const about = message.type === "note" ? "note" : `#${fold(message.tag)}`;
      this.unsaved = this.unsaved.filter((change) => !(change.hasFailed && change.about === about));
      this.unsaved.forEach((change) => (change.isReplaced ||= change.about === about));
      this.wasAskedToClose = false;
      const change = { message, about };
      this.unsaved.push(change);
      this.send(change);
    }

    send(change) {
      change.isRetry = change.hasFailed;
      change.hasFailed = false;
      change.sending = send({ ...change.message, id: this.data.itemID }).then((answer) => {
        change.hasFailed = answer?.type !== "edited";
        change.isOutdated = answer?.reason === "changed";
        // Somewhere now holds these words, so nothing older is expected there.
        if (!change.hasFailed && change.about === "note") this.sentNotes = this.sentNotes.slice(this.sentNotes.lastIndexOf(change.message.text));
        if (!change.hasFailed || change.isReplaced) this.unsaved = this.unsaved.filter((each) => each !== change);
        this.drawError();
        this.wait();
      });
      this.drawError();
    }

    /** The line at the bottom says what couldn't be saved, or that it is being tried again. */
    drawError() {
      const line = this.errorLine();
      if (!line && !this.error) return;
      const height = this.card.getBoundingClientRect().height;
      const isNew = line && line.textContent !== this.error?.textContent;
      this.error?.remove();
      this.error = line;
      if (line) this.card.append(line);
      if (isNew) line.animate([{ opacity: 0 }, { opacity: 1 }], { duration: ARRIVE, easing: EASE_OUT });
      this.resize(height);
    }

    errorLine() {
      const { failed } = this;
      if (!failed.length) return this.unsaved.some((change) => change.isRetry) ? this.message("Saving") : null;
      const notes = failed.filter((change) => change.about === "note").length;
      const text = !notes ? "Couldn’t save the tags" : notes === failed.length ? "Couldn’t save the note" : "Couldn’t save your changes";
      // The page has outlived the extension, which can't be reached again from here.
      if (!chrome.runtime?.id) return this.message(notes ? `${text}, copy it and reload the page` : text);
      if (failed.every((change) => change.isOutdated)) return this.message("The note was changed in Somewhere");
      return this.message(text, button("Try again", "button", () => failed.forEach((change) => this.send(change))));
    }

    render() {
      const { state } = this.data;
      const before = this.shown;
      this.shown = state;
      // Several images report how far they've got. The ensō carries on rather than starting again.
      if (state === "saving" && before === "saving") {
        this.card.querySelector(".words")?.replaceWith(this.words(...this.savingWords()));
        return;
      }
      const height = before ? this.card.getBoundingClientRect().height : 0;
      const head = this.card.querySelector(".head");
      this.extra = null;
      if (state === "saved") {
        this.extra = this.quickAdd();
        this.card.replaceChildren(this.head(drawLogo(), "Saved to Somewhere"), this.extra);
      } else if (state === "duplicate") {
        this.card.replaceChildren(this.head(drawLogo(), "Already in Somewhere"));
      } else if (state === "batch" && this.data.saved) {
        const { saved, failed } = this.data;
        this.card.replaceChildren(this.head(drawLogo(), !failed ? `Saved ${saved} to Somewhere` : `Saved ${saved}, couldn’t save ${failed}`));
      } else if (state === "batch") {
        this.card.replaceChildren(this.message("Couldn’t save these images"));
      } else if (state === "saving") {
        this.card.replaceChildren(this.head(drawEnso(), ...this.savingWords()));
      } else {
        this.card.replaceChildren(this.failure());
      }
      this.card.append(this.countdown);
      if (before) this.settle(height, head);
      const success = state === "saved" || (state === "batch" && this.data.hasNewSaves && !this.data.failed);
      if (success && before !== state) celebrate(this.card.querySelector(".logo"));
    }

    savingWords() {
      const { count, saved } = this.data;
      if (this.data.request?.what === "youtube") return ["Downloading YouTube video"];
      return count > 1 ? [`Saving ${count} images`, `${saved ?? 0} of ${count} saved`] : ["Saving to Somewhere"];
    }

    words(text, detail) {
      const words = el("div", "words", el("p", "strong", text));
      if (detail) words.append(el("p", "muted", detail));
      return words;
    }

    head(mark, text, detail) {
      return el("div", "row head", el("div", "mark", mark), this.words(text, detail));
    }

    /** Moves from what the card showed to what it shows now: the old words rise away as the new ones
     *  rise in, the ensō stops turning and spreads like ink as the logo lands, and the card grows to fit. */
    settle(height, oldHead) {
      const still = prefersLessMotion();
      const fade = (node, from, to, options) => node.animate([from, to], { easing: EASE_OUT, fill: "backwards", ...options });
      const newHead = this.card.querySelector(".head");
      const oldMark = oldHead?.querySelector(".mark > svg");
      const oldWords = oldHead?.querySelector(".words");
      if (newHead && oldWords) {
        const words = newHead.querySelector(".words");
        oldWords.classList.add("leaving");
        words.append(oldWords);
        fade(oldWords, { opacity: 1, transform: "none" }, { opacity: 0, transform: still ? "none" : "translateY(-6px)" }, { duration: 150, fill: "forwards" }).finished.then(() => oldWords.remove(), () => {});
        for (const line of words.children) {
          if (line !== oldWords) fade(line, { opacity: 0, transform: still ? "none" : "translateY(6px)" }, { opacity: 1, transform: "none" }, { duration: 260, delay: 100 });
        }
      }
      const mark = newHead?.querySelector(".mark > svg");
      if (mark && oldMark && mark.classList.value !== oldMark.classList.value) {
        oldMark.classList.add("closed");
        mark.before(oldMark);
        fade(oldMark, { opacity: 1, transform: "none" }, { opacity: 0, transform: still ? "none" : "scale(1.4)" }, { duration: 300, fill: "forwards" }).finished.then(() => oldMark.remove(), () => {});
        fade(mark, { opacity: 0 }, { opacity: 1 }, { duration: 180, delay: 80 });
      } else if (mark && !oldMark) {
        fade(mark, { opacity: 0 }, { opacity: 1 }, { duration: 260 });
      }
      for (const node of this.card.children) {
        if (node === newHead || node === this.countdown) continue;
        fade(node, { opacity: 0, transform: still ? "none" : "translateY(-4px)" }, { opacity: 1, transform: "none" }, { duration: 280, delay: 120 });
      }
      this.resize(height, SETTLE - 100);
      this.settledAt = performance.now() + SETTLE;
    }

    /** Eases the card from its old height to its new one. */
    resize(height, duration = 240) {
      const now = this.card.getBoundingClientRect().height;
      if (!height || Math.abs(now - height) < 1 || prefersLessMotion()) return;
      this.card.animate([{ height: `${height}px` }, { height: `${now}px` }], { duration, easing: EASE_OUT });
    }

    message(text, ...actions) {
      return el("div", "row message", el("p", "strong", text), ...actions);
    }

    failure() {
      const { reason, request } = this.data;
      const what = this.data.what ?? "image";
      if (reason === "missing") {
        const get = DOWNLOAD_URL && button("Get Somewhere", "button primary", () => open(DOWNLOAD_URL, "_blank", "noopener"));
        return this.message("Somewhere isn’t on this Mac", ...(get ? [get] : []));
      }
      if (reason === "youtubeSetup") return el("div", "row message", this.words("YouTube downloader needed", "Run brew install yt-dlp ffmpeg deno in Terminal"));
      if (reason === "unsupported") return this.message(`Somewhere can’t save this kind of ${what}`);
      if (reason === "tooLarge") return this.message(`This ${what} is over 100 MB`);
      if (reason === "noPicker") return this.message("Chrome only picks colours on https pages");
      if (reason === "moved") return this.message("The tab changed before the screenshot was done");
      if (reason === "invalid") return this.message(`Somewhere can’t save this ${what}`);
      const retry = button("Try again", "button", async () => {
        retry.disabled = true;
        // Only fails when the extension was updated or removed since the page was opened.
        const answer = await send({ type: "retry", request, id: this.id });
        if (answer?.type === "failed") {
          const height = this.card.getBoundingClientRect().height;
          const message = this.message("Reload the page to try again");
          this.card.replaceChildren(message);
          arrive(message);
          this.resize(height);
        } else this.close();
      });
      const text = reason === "youtubeDownload" ? "Couldn’t download this YouTube video" : `Couldn’t save this ${what}`;
      return this.message(text, ...(request && !request.noRetry ? [retry] : []));
    }

    showExtra(...nodes) {
      const height = this.card.getBoundingClientRect().height;
      const extra = el("div", "words", ...nodes);
      extra.style.gap = "12px";
      this.extra.replaceWith(extra);
      this.extra = extra;
      this.resize(height);
    }

    // MARK: - Tags

    /** A tag field ready to type in, and a button for a note. */
    quickAdd() {
      const input = el("input");
      input.setAttribute("aria-label", "Add tag");
      const field = el("div", "field", drawIcon("tag", 14, "#566377"), input);
      const note = button("", "square", () => this.editNote());
      note.setAttribute("aria-label", "Add note");
      note.append(drawIcon("note", 16));
      const list = el("div");
      list.hidden = true;
      let all = null;
      let highlighted = -1;

      const suggestions = () => suggest(input.value, all ?? [], this.tags);
      const drawList = () => {
        const height = this.card.getBoundingClientRect().height;
        if (root.activeElement !== input) {
          list.hidden = true;
          this.resize(height, 180);
          return;
        }
        list.replaceChildren(
          ...suggestions().map((tag, index) => {
            const row = button(tag, index === highlighted ? "suggestion on" : "suggestion", () => add(tag));
            row.tabIndex = -1;
            // Keeps the cursor in the field.
            row.addEventListener("pointerdown", (event) => event.preventDefault());
            return row;
          }),
        );
        list.hidden = !list.childElementCount;
        this.resize(height, 180);
      };
      const draw = () => {
        const chips = this.tags.map((tag) => {
          const remove = button("", "", () => change("removeTag", tag));
          remove.setAttribute("aria-label", `Remove ${tag}`);
          remove.append(drawIcon("close", 14, "#566377"));
          return el("div", "chip", el("span", "", tag), remove);
        });
        // The field itself stays put, or it would lose the cursor.
        field.querySelectorAll(".chip").forEach((chip) => chip.remove());
        input.before(...chips);
        input.placeholder = this.tags.length ? "" : "Add a tag";
        drawList();
      };
      const change = (type, tag) => {
        const isNew = type === "addTag" && !this.tags.some((each) => fold(each) === fold(tag));
        this.tags = this.tags.filter((each) => fold(each) !== fold(tag));
        if (type === "addTag") this.tags.push(tag);
        this.change({ type, tag });
        draw();
        if (isNew) arrive(input.previousElementSibling);
        input.focus();
      };
      const add = (text) => {
        input.value = "";
        highlighted = -1;
        const tag = text.replace(/^[\s#]+/, "").replace(/\s+/g, " ").trim();
        // In the library's own spelling, as Somewhere will save it.
        if (tag) change("addTag", all?.find((each) => fold(each) === fold(tag)) ?? tag);
      };
      const addAll = (text) => text.split(",").forEach(add);

      field.addEventListener("click", () => input.focus());
      // The library's tags are asked for once the field is first used.
      input.addEventListener("focus", async () => {
        drawList();
        if (all) return;
        all = [];
        all = (await send({ type: "tags" }))?.tags ?? [];
        drawList();
      });
      input.addEventListener("blur", drawList);
      input.addEventListener("input", () => {
        highlighted = -1;
        // A comma ends a tag, as in the app.
        if (input.value.includes(",")) addAll(input.value);
        drawList();
      });
      input.addEventListener("keydown", (event) => {
        if (event.isComposing) return;
        const found = suggestions();
        if (event.key === "Enter") {
          event.preventDefault();
          if (found[highlighted]) add(found[highlighted]);
          else if (input.value.trim()) addAll(input.value);
          else this.close();
        } else if (event.key === "Backspace" && !input.value && this.tags.length) {
          change("removeTag", this.tags.at(-1));
        } else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
          event.preventDefault();
          highlighted = Math.min(Math.max(highlighted + (event.key === "ArrowDown" ? 1 : -1), -1), found.length - 1);
          drawList();
        }
      });

      draw();
      return el("div", "quick", el("div", "line", field, note), list);
    }

    // MARK: - Note

    editNote() {
      const area = el("textarea");
      area.placeholder = "Note";
      area.setAttribute("aria-label", "Note");
      area.addEventListener("input", () => {
        this.draft = area.value;
        clearTimeout(this.pause);
        this.pause = setTimeout(() => this.saveNote(), NOTE_PAUSE);
      });
      area.addEventListener("keydown", (event) => {
        if (event.key === "Enter" && event.metaKey) this.close();
      });
      this.showExtra(area, el("div", "end", button("Done", "button primary", () => this.close())));
      area.focus();
    }

    /** Sends the note if it has changed since it was last sent. */
    saveNote() {
      clearTimeout(this.pause);
      if (this.draft === undefined || this.draft === this.sentNote) return;
      this.sentNote = this.draft;
      this.change({ type: "note", text: this.draft, known: [this.sentNotes[0], ...this.sentNotes.slice(1).slice(-50)] });
      this.sentNotes.push(this.draft);
    }
  }

  const fold = (word) => word.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase();

  /** The same order as in the app: tags that start with the words, then ones that contain them. */
  function suggest(text, all, used) {
    const query = fold(text.trim().replace(/^#+/, "").trim());
    const taken = new Set(used.map(fold));
    const free = all.filter((tag) => !taken.has(fold(tag)));
    const starting = free.filter((tag) => fold(tag).startsWith(query));
    const containing = free.filter((tag) => !fold(tag).startsWith(query) && fold(tag).includes(query));
    return [...starting, ...containing].slice(0, MAX_SUGGESTIONS);
  }

  chrome.runtime.onMessage.addListener((message, _, respond) => {
    // Kept out of screenshots.
    if (message.type === "hideCards") {
      isHidden = message.hidden;
      if (isHidden) host.remove();
      else if (cards.size) document.documentElement.append(host);
      respond(true);
      return;
    }
    if (message.type !== "card") return;
    const card = cards.get(message.card.id);
    if (card) card.update(message.card);
    else new Card(message.card);
  });
})();

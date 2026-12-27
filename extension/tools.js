// The choices some saves need first: an area to screenshot, which images to save, or a colour.
// Added to a page only when one of them is used. Built like the card, with DOM calls in a closed
// shadow root, so the page's styles and scripts can't reach in.
(() => {
  if (globalThis.somewhereTools) return;
  globalThis.somewhereTools = true;

  /** Images smaller than this on both sides are icons and spacers, not worth offering. */
  const MIN_IMAGE_SIDE = 100;
  /** What answers the pointer, and a layer coming and going. The times are the app's. */
  const PRESS = 100;
  const ARRIVE = 240;
  const LEAVE = 160;

  const STYLE = `
    :host { all: initial !important; position: fixed !important; inset: 0 !important; z-index: 2147483647 !important; }
    * { box-sizing: border-box; margin: 0; font: 400 14px/20px "Somewhere Sans", system-ui, sans-serif; color: #161616; }
    button { all: unset; box-sizing: border-box; cursor: pointer; font: 500 14px/20px "Somewhere Sans", system-ui, sans-serif; color: #161616; }
    button:focus-visible { outline: 2px solid #12233c; outline-offset: 2px; }
    .button { display: flex; align-items: center; justify-content: center; gap: 6px; height: 28px; padding: 0 12px; flex-shrink: 0; border: 1px solid #dadada; border-radius: 6px; background: #fff; }
    .button { transition: background-color ${PRESS}ms ease-out, opacity ${PRESS}ms ease-out, transform ${PRESS}ms ease-out; }
    .button:hover { background: #f3f5f8; }
    .button:active { transform: scale(0.97); }
    .button[disabled] { opacity: 0.4; cursor: default; transform: none; }
    .steady { min-width: 104px; font-variant-numeric: tabular-nums; }
    .primary { border-color: #12233c; background: #12233c; color: #ffffff; }
    .primary:hover { background: #12233c; opacity: 0.9; }
    .icon { width: 28px; padding: 0; }
    .icon:active { transform: scale(0.9); }
    .strong { font-weight: 500; }
    .muted { color: #566377; }
    .row { display: flex; align-items: center; gap: 8px; }
    .grow { flex: 1; min-width: 0; }
    .float { position: absolute; top: 16px; right: 16px; display: flex; align-items: center; gap: 12px; width: 320px; max-width: calc(100vw - 32px);
      padding: 12px 12px 12px 16px; background: #fff; border-radius: 10px; box-shadow: 0 12px 32px rgb(18 35 60 / 0.18), 0 1px 3px rgb(18 35 60 / 0.12); color-scheme: light; }

    .area { position: absolute; inset: 0; cursor: crosshair; background: rgb(18 35 60 / 0.25); }
    .area.drawing { background: none; }
    .area .hint { position: absolute; top: 16px; left: 50%; transform: translateX(-50%); padding: 6px 12px; border-radius: 6px; background: #12233c; color: #ffffff; pointer-events: none; }
    .area .box { position: absolute; display: none; border: 1px solid #ffffff; box-shadow: 0 0 0 100vmax rgb(18 35 60 / 0.25); }
    .area.drawing .box { display: block; }
    .area.drawing .hint { display: none; }

    .scrim { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; padding: 32px; background: rgb(18 35 60 / 0.4); }
    .sheet { display: flex; flex-direction: column; width: 960px; max-width: 100%; max-height: 100%; background: #fff; border-radius: 10px;
      box-shadow: 0 12px 32px rgb(18 35 60 / 0.18), 0 1px 3px rgb(18 35 60 / 0.12); color-scheme: light; overflow: hidden; }
    .sheet header { display: flex; align-items: center; gap: 8px; padding: 12px 12px 12px 16px; border-bottom: 1px solid #e6e6e6; }
    .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(144px, 1fr)); gap: 8px; padding: 16px; overflow-y: auto; }
    .tile { position: relative; display: block; aspect-ratio: 1; border-radius: 6px; overflow: hidden; background: #f3f5f8; }
    .tile img { display: block; width: 100%; height: 100%; object-fit: cover; }
    .tile { transition: transform ${PRESS}ms ease-out; }
    .tile:active { transform: scale(0.97); }
    .tile::after { content: ""; position: absolute; inset: 0; border-radius: 6px; box-shadow: inset 0 0 0 1px rgb(18 35 60 / 0.1); transition: box-shadow ${PRESS}ms ease-out; }
    .tile.on::after { box-shadow: inset 0 0 0 3px #12233c; }
    .tick { position: absolute; top: 8px; right: 8px; width: 20px; height: 20px; border-radius: 10px; background: #12233c; opacity: 0; transform: scale(0.6);
      transition: opacity 150ms ease-out, transform 150ms ease-out; }
    .tile.on .tick { opacity: 1; transform: none; }
    .empty { padding: 48px 16px; text-align: center; }
    svg { display: block; flex-shrink: 0; }

    @keyframes fade { from { opacity: 0; } }
    @keyframes grow { from { opacity: 0; transform: scale(0.96); } }
    .hint, .scrim { animation: fade ${ARRIVE}ms ease-out; }
    .sheet, .float { animation: grow ${ARRIVE}ms cubic-bezier(0.2, 0.8, 0.2, 1); }
    /* The page can be used again while the layer fades. */
    :host(.leaving) { opacity: 0 !important; pointer-events: none !important; transition: opacity ${LEAVE}ms ease-in !important; }
    @media (prefers-reduced-motion: reduce) {
      .sheet, .float { animation-name: fade; }
      .button:active, .tile:active, .tick { transform: none; }
    }
  `;

  const ICONS = {
    close: "M10.586 12.001L4.929 6.344c-.359-.41-.404-1.01 0-1.414c.404-.405 1.005-.359 1.414 0L12 10.586l5.657-5.656c.409-.359 1.01-.404 1.414 0s.359 1.005 0 1.414l-5.657 5.657l5.657 5.656c.359.41.404 1.011 0 1.415s-1.005.359-1.414 0L12 13.415l-5.657 5.657c-.409.359-1.01.404-1.414 0s-.359-1.005 0-1.414Z",
    check: "M19.495 6.255c.39.39.39 1.024 0 1.414l-9.9 9.9a1 1 0 0 1-1.414 0l-4.596-4.596a1 1 0 0 1 1.414-1.415l3.889 3.89l9.193-9.193a1 1 0 0 1 1.414 0",
  };

  function el(tag, className, ...children) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    node.append(...children);
    return node;
  }

  function button(label, className, onClick) {
    const node = el("button", className, label);
    node.type = "button";
    node.addEventListener("click", onClick);
    return node;
  }

  function drawIcon(name, size, colour) {
    const ns = "http://www.w3.org/2000/svg";
    const svg = document.createElementNS(ns, "svg");
    for (const [key, value] of Object.entries({ width: size, height: size, viewBox: "0 0 24 24", "aria-hidden": "true" })) {
      svg.setAttribute(key, value);
    }
    const path = document.createElementNS(ns, "path");
    path.setAttribute("fill", colour);
    path.setAttribute("d", ICONS[name]);
    svg.append(path);
    return svg;
  }

  function closeButton(onClick) {
    const node = button("", "button icon", onClick);
    node.append(drawIcon("close", 14, "#161616"));
    node.setAttribute("aria-label", "Close");
    return node;
  }

  /** A layer over the whole page. Resolves with what `build` passes to `finish`, and fades away after that
   *  unless it `leavesAtOnce`. */
  function overlay(build, { leavesAtOnce = false } = {}) {
    return new Promise((resolve) => {
      const host = document.createElement("div");
      const root = host.attachShadow({ mode: "closed" });
      const sheet = new CSSStyleSheet();
      sheet.replaceSync(STYLE);
      root.adoptedStyleSheets = [sheet];
      // Typing and clicks here shouldn't reach the page.
      for (const type of ["keydown", "keyup", "keypress", "pointerdown", "mousedown", "click", "wheel"]) {
        host.addEventListener(type, (event) => event.stopPropagation());
      }
      let isDone = false;
      const finish = (value) => {
        if (isDone) return;
        isDone = true;
        removeEventListener("keydown", onKey, true);
        host.classList.add("leaving");
        if (leavesAtOnce) host.remove();
        else setTimeout(() => host.remove(), LEAVE);
        resolve(value);
      };
      const onKey = (event) => {
        if (event.key !== "Escape") return;
        event.preventDefault();
        event.stopPropagation();
        finish(null);
      };
      addEventListener("keydown", onKey, true);
      root.append(build(finish));
      document.documentElement.append(host);
    });
  }

  // MARK: - An area

  function pickArea() {
    return overlay((finish) => {
      const box = el("div", "box");
      const area = el("div", "area", el("p", "hint", "Drag over what to save"), box);
      let start = null;
      let rect = null;
      area.addEventListener("pointerdown", (event) => {
        start = { x: event.clientX, y: event.clientY };
        area.setPointerCapture(event.pointerId);
      });
      area.addEventListener("pointermove", (event) => {
        if (!start) return;
        const x = Math.min(start.x, event.clientX);
        const y = Math.min(start.y, event.clientY);
        rect = { x, y, width: Math.abs(event.clientX - start.x), height: Math.abs(event.clientY - start.y) };
        Object.assign(box.style, { left: `${x}px`, top: `${y}px`, width: `${rect.width}px`, height: `${rect.height}px` });
        area.classList.add("drawing");
      });
      area.addEventListener("pointerup", () => {
        start = null;
        // A click, not a drag: try again.
        if (!rect || rect.width < 4 || rect.height < 4) {
          rect = null;
          area.classList.remove("drawing");
          return;
        }
        finish({ ...rect, viewWidth: innerWidth });
      });
      return area;
    }, { leavesAtOnce: true }).then(async (rect) => {
      // Gone from the screen before it is captured.
      await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
      return rect;
    });
  }

  // MARK: - Every image

  function pageImages() {
    const seen = new Set();
    const images = [];
    for (const image of document.images) {
      const url = image.currentSrc || image.src;
      if (!url || seen.has(url)) continue;
      // Images further down that haven't loaded yet have no size of their own, only the one they're shown at.
      const width = image.complete ? image.naturalWidth : image.width;
      const height = image.complete ? image.naturalHeight : image.height;
      if (width < MIN_IMAGE_SIDE && height < MIN_IMAGE_SIDE && (image.complete || width || height)) continue;
      seen.add(url);
      images.push(url);
    }
    return images;
  }

  function chooseImages() {
    const urls = pageImages();
    return overlay((finish) => {
      const chosen = new Set();
      const count = el("p", "muted");
      // Both keep their width as their words change, so neither moves from under the pointer.
      const save = button("", "button primary steady", () => finish([...chosen]));
      const all = button("Select all", "button steady", () => {
        const isAll = chosen.size === urls.length;
        chosen.clear();
        if (!isAll) urls.forEach((url) => chosen.add(url));
        draw();
      });
      const tiles = urls.map((url) => {
        const image = el("img");
        image.src = url;
        image.alt = "";
        image.loading = "lazy";
        image.decoding = "async";
        const tick = el("span", "tick", drawIcon("check", 20, "#ffffff"));
        const tile = button("", "tile", () => {
          if (chosen.has(url)) chosen.delete(url);
          else chosen.add(url);
          draw();
        });
        tile.append(image, tick);
        return { url, tile };
      });
      const draw = () => {
        for (const { url, tile } of tiles) {
          tile.classList.toggle("on", chosen.has(url));
          tile.setAttribute("aria-pressed", String(chosen.has(url)));
        }
        save.textContent = chosen.size ? `Save ${chosen.size}` : "Save";
        save.disabled = !chosen.size;
        all.textContent = chosen.size === urls.length ? "Select none" : "Select all";
        count.textContent = urls.length === 1 ? "1 image" : `${urls.length} images`;
      };
      draw();
      const header = el("header", "", el("div", "row grow", el("p", "strong", "Choose images"), count), ...(urls.length ? [all, save] : []), closeButton(() => finish(null)));
      const body = urls.length ? el("div", "grid", ...tiles.map(({ tile }) => tile)) : el("p", "empty muted", "No images on this page");
      const scrim = el("div", "scrim", el("div", "sheet", header, body));
      scrim.addEventListener("click", (event) => {
        if (event.target === scrim) finish(null);
      });
      requestAnimationFrame(() => (urls.length ? all : header.lastChild).focus());
      return scrim;
    });
  }

  // MARK: - A colour

  function pickColour() {
    // Chrome only has an eyedropper on https pages.
    if (!globalThis.EyeDropper) return Promise.resolve({ unavailable: true });
    return overlay((finish) => {
      // Chrome only opens the eyedropper for a click, so the panel asks for one.
      const pick = button("Pick", "button primary", async () => {
        panel.style.display = "none";
        try {
          const { sRGBHex } = await new EyeDropper().open();
          finish(sRGBHex);
        } catch {
          finish(null);
        }
      });
      const panel = el("div", "float", el("p", "strong grow", "Pick a colour"), pick, closeButton(() => finish(null)));
      requestAnimationFrame(() => pick.focus());
      return panel;
    });
  }

  const TOOLS = { pickArea, chooseImages, pickColour };

  chrome.runtime.onMessage.addListener((message, _, respond) => {
    const tool = TOOLS[message.type];
    if (!tool) return false;
    tool().then(respond, () => respond(null));
    return true; // Answers later.
  });
})();

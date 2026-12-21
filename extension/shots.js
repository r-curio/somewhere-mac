import { SaveError } from "./somewhere.js";
import { run } from "./image.js";

/** Chrome allows two captures a second. */
const CAPTURE_GAP = 550;
/** Taller than this, in pixels, and the picture is cut off: more than most canvases can hold. */
const MAX_HEIGHT = 30_000;

let lastCapture = 0;

/** What is on screen in the tab, without Somewhere's own cards. */
export async function visible(tabId) {
  return toBlob(await withoutCards(tabId, () => capture(tabId)));
}

/** Part of what is on screen. `rect` is in the page's points, as `pickArea` in tools.js gives it. */
export async function area(tabId, rect) {
  const shot = await withoutCards(tabId, () => capture(tabId));
  const scale = shot.width / rect.viewWidth;
  const width = Math.max(1, Math.round(rect.width * scale));
  const height = Math.max(1, Math.round(rect.height * scale));
  const canvas = new OffscreenCanvas(width, height);
  canvas.getContext("2d").drawImage(shot, Math.round(rect.x * scale), Math.round(rect.y * scale), width, height, 0, 0, width, height);
  return canvas.convertToBlob({ type: "image/png" });
}

/** The whole page, captured a screen at a time while it scrolls, then put back as it was. */
export async function fullPage(tabId) {
  const target = { tabId, frameIds: [0] };
  const page = await run(target, measure);
  if (!page) throw new SaveError("download", "Could not measure the page");
  return withoutCards(tabId, async () => {
    let canvas;
    let scale;
    try {
      for (let top = 0; ; top += page.view) {
        const scrolled = await run(target, scrollTo, [top]);
        // Headers that stay on screen would be in every screen, so after the first they are hidden.
        if (top > 0 && top === page.view) await run(target, hideFixed, [true]);
        const shot = await capture(tabId);
        scale ??= shot.width / page.width;
        const height = Math.min(page.height, Math.floor(MAX_HEIGHT / scale));
        canvas ??= new OffscreenCanvas(shot.width, Math.round(height * scale));
        // At the bottom the page can't scroll as far as asked, so the top of this screen was captured already.
        const skipped = Math.round((top - (scrolled ?? top)) * scale);
        const drawn = Math.min(shot.height - skipped, canvas.height - Math.round(top * scale));
        if (drawn > 0) canvas.getContext("2d").drawImage(shot, 0, skipped, shot.width, drawn, 0, Math.round(top * scale), shot.width, drawn);
        if (top + page.view >= height) break;
      }
    } finally {
      await run(target, hideFixed, [false]);
      await run(target, scrollTo, [page.y, page.x]);
    }
    return canvas.convertToBlob({ type: "image/png" });
  });
}

async function capture(tabId) {
  return createImageBitmap(await captureBlob(tabId, { format: "png" }));
}

/**
 * What the tab shows, as a picture. Every capture goes through here, to keep to Chrome's limit. Fails
 * when the tab is no longer the one on screen, rather than capturing another tab.
 */
export async function captureBlob(tabId, options) {
  const wait = lastCapture + CAPTURE_GAP - Date.now();
  if (wait > 0) await new Promise((resolve) => setTimeout(resolve, wait));
  lastCapture = Date.now();
  const tab = await chrome.tabs.get(tabId);
  if (!tab.active) throw new SaveError("moved", "The tab is no longer on screen");
  const url = await chrome.tabs.captureVisibleTab(tab.windowId, options);
  // Checked again: the tab can change while Chrome captures.
  if (!(await chrome.tabs.get(tabId)).active) throw new SaveError("moved", "The tab is no longer on screen");
  return (await fetch(url)).blob();
}

async function toBlob(bitmap) {
  const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
  canvas.getContext("2d").drawImage(bitmap, 0, 0);
  return canvas.convertToBlob({ type: "image/png" });
}

async function withoutCards(tabId, work) {
  const hide = (hidden) => chrome.tabs.sendMessage(tabId, { type: "hideCards", hidden }, { frameId: 0 }).catch(() => {});
  await hide(true);
  try {
    return await work();
  } finally {
    await hide(false);
  }
}

// MARK: - In the page

// These are copied into the page, so they can't use anything outside themselves.

function measure() {
  const root = document.scrollingElement ?? document.documentElement;
  return { height: root.scrollHeight, width: innerWidth, view: innerHeight, x: scrollX, y: scrollY };
}

/** Resolves once the page has been drawn where it was scrolled to, with where that is. */
function scrollTo(top, left = 0) {
  window.scrollTo({ top, left, behavior: "instant" });
  return new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve(scrollY))));
}

function hideFixed(hide) {
  const key = "somewhereHidden";
  if (!hide) {
    for (const [element, visibility] of globalThis[key] ?? []) element.style.visibility = visibility;
    globalThis[key] = null;
    return;
  }
  const hidden = [];
  for (const element of document.body?.querySelectorAll("*") ?? []) {
    const style = getComputedStyle(element);
    if (style.position === "sticky") {
      // Only bars stuck across the page, which would repeat on every screen. Sticky sidebars and
      // table headers belong where they are.
      const box = element.getBoundingClientRect();
      const isStuck = Math.abs(box.top - (parseFloat(style.top) || 0)) < 1 || Math.abs(innerHeight - box.bottom - (parseFloat(style.bottom) || 0)) < 1;
      if (!isStuck || box.width < innerWidth / 2) continue;
    } else if (style.position !== "fixed") {
      continue;
    }
    hidden.push([element, element.style.visibility]);
    element.style.visibility = "hidden";
  }
  globalThis[key] = hidden;
  return new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
}

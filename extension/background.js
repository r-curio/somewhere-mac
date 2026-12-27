import { ask } from "./somewhere.js";
import { canSave, hexColour, prepare, screenshot } from "./page.js";
import { area, fullPage, visible } from "./shots.js";
import { addFont } from "./font.js";

const MENU_ID = "save-to-somewhere";
const YOUTUBE_PAGE = "save-youtube-page";
const YOUTUBE_LINK = "save-youtube-link";
const YOUTUBE_VIDEOS = ["*://*.youtube.com/watch*", "*://*.youtube.com/shorts/*", "*://*.youtube.com/live/*", "*://youtu.be/*"];
/** Saves quicker than this go straight to "Saved", without flashing "Saving" first. */
const SAVING_DELAY = 600;
const EDIT_TIMEOUT = 15_000;
/** How long the toolbar button shows how a save went, on pages the card can't be shown on. */
const BADGE_FOR = 4000;

chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({
      id: MENU_ID,
      title: "Save to Somewhere",
      contexts: ["page", "frame", "selection", "link", "image", "video"],
    });
    const title = "Save YouTube video to Somewhere";
    chrome.contextMenus.create({ id: YOUTUBE_PAGE, title, contexts: ["page", "video"], documentUrlPatterns: YOUTUBE_VIDEOS });
    chrome.contextMenus.create({ id: YOUTUBE_LINK, title, contexts: ["link"], targetUrlPatterns: YOUTUBE_VIDEOS });
    // The saves that need a choice first, on the toolbar button's own menu.
    for (const [id, title] of Object.entries(ACTION_MENU)) chrome.contextMenus.create({ id, title, contexts: ["action"] });
  });
});

const ACTION_MENU = {
  "shot-area": "Screenshot an area",
  "shot-visible": "Screenshot what’s on screen",
  "shot-full": "Screenshot the whole page",
  images: "Every image on this page",
  colour: "Pick a colour",
};

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (tab?.id === undefined) return;
  if (ACTION_MENU[info.menuItemId]) {
    void useTool(info.menuItemId, tab);
    return;
  }
  if (info.menuItemId === YOUTUBE_PAGE || info.menuItemId === YOUTUBE_LINK) {
    const isLink = info.menuItemId === YOUTUBE_LINK;
    void save(tab.id, {
      what: "youtube",
      pageURL: isLink ? info.linkUrl : info.pageUrl ?? tab.url,
      pageTitle: isLink ? "" : tab.title,
    });
    return;
  }
  if (info.menuItemId !== MENU_ID) return;
  const request = { frameId: info.frameId ?? 0, pageURL: info.pageUrl ?? tab.url ?? "", pageTitle: tab.title ?? "" };
  const selection = info.selectionText?.trim() ?? "";
  if (info.mediaType === "image" && info.srcUrl) {
    Object.assign(request, { what: "image", url: info.srcUrl });
  } else if (info.mediaType === "video") {
    Object.assign(request, { what: "video", url: info.srcUrl ?? "" });
  } else if (hexColour(selection)) {
    Object.assign(request, { what: "colour", hex: hexColour(selection) });
  } else if (selection && (!info.linkUrl || /\s/.test(selection))) {
    // A single selected word on a link was most likely selected by the click itself.
    Object.assign(request, { what: "quote", selectionText: selection });
  } else if (info.linkUrl) {
    Object.assign(request, { what: "link", url: info.linkUrl });
  } else {
    Object.assign(request, { what: "page", pageURL: tab.url ?? request.pageURL, frameId: 0 });
  }
  void save(tab.id, request);
});

// The toolbar button, and its shortcut.
chrome.action.onClicked.addListener((tab) => {
  if (tab.id === undefined) return;
  if (!canSave(tab.url)) {
    void badge(tab.id, "failed", "Somewhere can’t save this page");
    return;
  }
  void save(tab.id, { what: "page", pageURL: tab.url, pageTitle: tab.title ?? "", frameId: 0, useSelection: true });
});

async function useTool(tool, tab) {
  const tabId = tab.id;
  const request = { pageURL: tab.url ?? "", pageTitle: tab.title ?? "", frameId: 0 };
  if (!canSave(tab.url)) {
    void badge(tabId, "failed", "Somewhere can’t save this page");
    return;
  }
  try {
    if (tool === "shot-visible" || tool === "shot-full") {
      const blob = await (tool === "shot-visible" ? visible(tabId) : fullPage(tabId));
      // Taken again on Try again, it would show something else.
      return save(tabId, { ...request, what: "screenshot", noRetry: true }, undefined, async () => screenshot(blob, request));
    }
    const answer = await askPage(tabId, { type: { "shot-area": "pickArea", images: "chooseImages", colour: "pickColour" }[tool] });
    if (!answer) return;
    if (answer.unavailable) {
      await show(tabId, { id: crypto.randomUUID(), state: "failed", reason: "noPicker", what: "colour" });
      return;
    }
    if (tool === "shot-area") {
      const blob = await area(tabId, answer);
      return save(tabId, { ...request, what: "screenshot", noRetry: true }, undefined, async () => screenshot(blob, request));
    }
    if (tool === "colour") {
      const hex = hexColour(answer);
      if (hex) return save(tabId, { ...request, what: "colour", hex });
      return;
    }
    return saveImages(tabId, request, answer);
  } catch (error) {
    console.warn("Somewhere could not save", error);
    await show(tabId, { id: crypto.randomUUID(), state: "failed", reason: error.reason, what: { images: "image", colour: "colour" }[tool] ?? "screenshot" });
  }

  /** Asks the page, which shows the choice. */
  async function askPage(tabId, message) {
    try {
      await addFont(tabId);
      await chrome.scripting.executeScript({ target: { tabId }, files: ["tools.js"] });
    } catch {
      // A page Chrome keeps extensions out of.
      void badge(tabId, "failed", "Somewhere can’t do that on this page");
      return null;
    }
    const awake = stayAwake();
    try {
      return await chrome.tabs.sendMessage(tabId, message, { frameId: 0 });
    } finally {
      clearInterval(awake);
    }
  }
}

/** Each image is its own item. One card says how it went. */
async function saveImages(tabId, request, urls) {
  const id = crypto.randomUUID();
  const count = urls.length;
  let saved = 0;
  let hasNewSaves = false;
  let isShown = false;
  const slow = setTimeout(() => {
    isShown = true;
    void show(tabId, { id, state: "saving", count, saved });
  }, SAVING_DELAY);
  const awake = stayAwake();
  for (const url of urls) {
    try {
      const prepared = await prepare(tabId, { ...request, what: "image", url });
      const reply = await ask(prepared.message, prepared.files);
      if (reply.type === "saved") hasNewSaves = true;
      saved += 1;
      // The card counts them as they go.
      if (isShown) await show(tabId, { id, state: "saving", count, saved });
    } catch (error) {
      console.warn("Somewhere could not save", url.slice(0, 200), error);
    }
  }
  clearTimeout(slow);
  clearInterval(awake);
  await show(tabId, { id, state: "batch", saved, hasNewSaves, failed: urls.length - saved });
}

async function save(tabId, request, id = crypto.randomUUID(), preparing = () => prepare(tabId, request)) {
  const slow = setTimeout(() => show(tabId, { id, state: "saving", request, what: request.what }), SAVING_DELAY);
  const awake = stayAwake();
  let card;
  let what = request.what;
  let files = [];
  try {
    const prepared = await preparing();
    what = prepared.what;
    files = prepared.files;
    const { type, ...reply } = await ask(prepared.message, files);
    card = { ...reply, itemID: reply.id, state: type };
  } catch (error) {
    console.warn("Somewhere could not save", error);
    card = { state: "failed", reason: error.reason };
  } finally {
    for (const file of files) await file.finish?.();
  }
  clearTimeout(slow);
  clearInterval(awake);
  await show(tabId, { ...card, id, request, what });
}

/** Chrome stops an extension that has done nothing for 30 seconds, even in the middle of a download. */
function stayAwake() {
  return setInterval(() => chrome.runtime.getPlatformInfo(), 20_000);
}

// A card that is waiting keeps a connection open. If Chrome stops the extension it breaks, and the
// card says the save failed instead of waiting for ever.
chrome.runtime.onConnect.addListener(() => {});

/** The card is added only when there is something to show, so Somewhere runs on no page until it is used. */
async function show(tabId, card) {
  try {
    await addFont(tabId);
    await chrome.scripting.executeScript({ target: { tabId }, files: ["card.js"] });
    await chrome.tabs.sendMessage(tabId, { type: "card", card }, { frameId: 0 });
  } catch {
    // A page Chrome keeps extensions out of, such as a PDF, or one that was closed.
    if (card.state !== "saving") await badge(tabId, card.state, null);
  }
}

const BADGES = {
  saved: ["✓", "Saved to Somewhere"],
  duplicate: ["✓", "Already in Somewhere"],
  failed: ["!", "Couldn’t save this page"],
};

async function badge(tabId, state, title) {
  const [text, words] = BADGES[state] ?? BADGES.failed;
  try {
    await chrome.action.setBadgeBackgroundColor({ tabId, color: "#12233c" });
    await chrome.action.setBadgeTextColor?.({ tabId, color: "#ffffff" });
    await chrome.action.setBadgeText({ tabId, text });
    await chrome.action.setTitle({ tabId, title: title ?? words });
    setTimeout(() => {
      chrome.action.setBadgeText({ tabId, text: "" }).catch(() => {});
      chrome.action.setTitle({ tabId, title: "Save to Somewhere" }).catch(() => {});
    }, BADGE_FOR);
  } catch {
    // The tab was closed.
  }
}

// From the card. Only these messages reach Somewhere, whatever else is sent.
const EDITS = new Set(["tags", "addTag", "removeTag", "note"]);

/** One at a time for each item, so each starts from what the one before left. Kept here rather than in
 *  the card, so edits still waiting are made even when the page is closed. */
const edits = new Map();

function edit(message) {
  const answer = (edits.get(message.id) ?? Promise.resolve()).then(() => ask({ ...message, deadline: Date.now() + EDIT_TIMEOUT }, undefined, EDIT_TIMEOUT));
  const settled = answer.then(() => {}, () => {}).then(() => {
    if (edits.get(message.id) === settled) edits.delete(message.id);
  });
  edits.set(message.id, settled);
  return answer;
}

chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (message.type === "retry" && sender.tab?.id !== undefined) {
    void save(sender.tab.id, message.request, message.id);
    return false;
  }
  if (!EDITS.has(message.type)) return false;
  const answer = message.type === "tags" ? ask(message) : edit(message);
  answer.then(respond, (error) => respond({ type: "failed", reason: error.reason }));
  return true; // Answers later.
});

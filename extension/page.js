import { SaveError } from "./somewhere.js";
import { download, loadImage, openFile, run } from "./image.js";
import { captureBlob } from "./shots.js";
import { readPost } from "./posts.js";

/**
 * What Somewhere is sent for each kind of save: the request, and the files after it. A `request` holds only
 * what the click told us, so it can be sent again by "Try again".
 */
export async function prepare(tabId, request) {
  switch (request.what) {
    case "image":
      return prepareImage(tabId, request);
    case "video":
      return prepareVideo(tabId, request);
    case "youtube":
      return { what: "video", message: { type: "youtube", pageURL: request.pageURL, title: request.pageTitle ?? "" }, files: [] };
    case "link":
      return prepareLink(tabId, request);
    case "quote":
      return prepareQuote(tabId, request);
    case "colour":
      return { what: "colour", message: save("colour", "", request.pageURL, request.hex), files: [] };
    default:
      return preparePage(tabId, request);
  }
}

/** Chrome's own pages, and others that aren't on the web or on this Mac. */
export function canSave(url) {
  return /^(https?|file):/.test(url ?? "");
}

/** A screenshot taken already, since the card mustn't be in it. */
export function screenshot(blob, request) {
  return { what: "screenshot", message: { ...save("file", request.pageTitle, request.pageURL), screenshot: true }, files: [{ role: "original", blob }] };
}

/** "#A4502B" for a hex code such as "#a4502b" or "#A52", or `null`. The "#" is needed, since words like "facade" are hex too. */
export function hexColour(text) {
  const match = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec(text?.trim() ?? "");
  if (!match) return null;
  const digits = match[1].length === 3 ? [...match[1]].map((digit) => digit + digit).join("") : match[1];
  return `#${digits.toUpperCase()}`;
}

const save = (kind, title, pageURL, text) => ({ type: "save", kind, title: title ?? "", pageURL, ...(text ? { text } : {}) });

async function prepareImage(tabId, request) {
  const { blob, title } = await loadImage(tabId, { imageURL: request.url, frameId: request.frameId, pageURL: request.pageURL });
  return { what: "image", message: save("file", title || request.pageTitle, request.pageURL), files: [{ role: "original", blob }] };
}

async function prepareVideo(tabId, request) {
  // Streamed pieces of a video, as on most video sites, can't be saved, but the page can.
  if (!/^(https?|file):/.test(request.url ?? "")) return preparePage(tabId, request);
  const opened = await openFile(request.url, request.pageURL);
  if (!opened) return preparePage(tabId, request);
  const files = [{ role: "original", stream: opened.response.body, finish: opened.finish }];
  // For videos macOS can't play, like WebM, which Somewhere shows as their poster.
  const poster = await run({ tabId, frameIds: [request.frameId] }, describeVideo, [request.url]);
  const cover = poster && (await download(poster, request.pageURL));
  if (cover) files.push({ role: "cover", blob: cover });
  return { what: "video", message: save("file", request.pageTitle, request.pageURL), files };
}

async function prepareLink(tabId, request) {
  if (isPDF(request.url)) return preparePDF(request.url, "", request.url);
  // A post on a site that can be asked without opening it, or one in the timeline that was clicked.
  const post = await readPost(request.url, tabId);
  const saved = post && (await preparePost(post));
  if (saved) return saved;
  const text = await run({ tabId, frameIds: [request.frameId] }, linkText, [request.url]);
  // Somewhere reads the page itself, since it isn't open here.
  return { what: "link", message: save("link", text, request.url), files: [] };
}

async function prepareQuote(tabId, request) {
  const found = await run({ tabId, frameIds: [request.frameId] }, describeSelection);
  // Chrome's PDF viewer can't be read, but tells us the text.
  const text = (found?.text || request.selectionText || "").trim();
  if (!text) throw new SaveError("invalid");
  const pageURL = request.frameId === 0 && !isPDF(request.pageURL) ? withTextFragment(request.pageURL, text) : request.pageURL;
  return { what: "quote", message: save("quote", request.pageTitle, pageURL, text), files: [] };
}

async function preparePage(tabId, request) {
  if (!canSave(request.pageURL)) throw new SaveError("invalid");
  // Taken first, before the card can be in it.
  const screenshot = captureTab(tabId);
  const found = await run({ tabId, frameIds: [0] }, describePage);
  // The toolbar button and shortcut save what is selected, if anything is.
  if (request.useSelection && found?.selection) return prepareQuote(tabId, { ...request, frameId: 0, selectionText: found.selection });
  if (found?.isPDF || (!found && isPDF(request.pageURL))) return preparePDF(request.pageURL, found?.title ?? request.pageTitle, request.pageURL);

  const post = await readPost(request.pageURL, tabId, { isOpen: true });
  const saved = post && (await preparePost(post, request.pageURL));
  if (saved) return saved;

  const embed = await oEmbed(request.pageURL);
  const title = embed?.title || found?.title || request.pageTitle;
  let picture;
  for (const url of [...(embed?.pictures ?? []), ...(found?.pictures ?? [])]) {
    picture = await download(url, request.pageURL);
    if (picture?.type.startsWith("image/") || picture?.type === "") break;
    picture = undefined;
  }
  picture ??= await screenshot;
  const files = picture ? [{ role: "original", blob: picture }] : [];
  for (const url of found?.icons ?? [new URL("/favicon.ico", request.pageURL).href]) {
    const icon = await download(url, request.pageURL);
    if (icon) {
      files.push({ role: "icon", blob: icon });
      break;
    }
  }
  // What Somewhere needs to tell a product, book, film or recipe from an ordinary page.
  const facts = found ? { structuredData: found.structuredData, meta: found.meta } : {};
  return { what: "page", message: { ...save("link", title, request.pageURL), ...facts }, files };
}

/**
 * The first photo or video is the original. Other photos follow it, and a video's poster is its cover.
 * `undefined` when nothing of it could be had, so it is saved as a link instead.
 */
async function preparePost(post, pageURL = post.address) {
  const files = [];
  for (const each of post.media) {
    const role = files.length ? "extra" : "original";
    const poster = each.isVideo && each.poster ? await download(each.poster, pageURL) : undefined;
    // Only the first can be a video, as Somewhere shows a post's video and keeps its other photos.
    const opened = each.isVideo && role === "original" ? await openFile(each.url, pageURL) : undefined;
    if (opened) {
      files.push({ role, stream: opened.response.body, finish: opened.finish });
      if (poster) files.push({ role: "cover", blob: poster });
    } else if (each.isVideo) {
      // The video couldn't be had, so its poster stands in.
      if (poster) files.push({ role, blob: poster });
    } else {
      const blob = await download(each.url, pageURL);
      if (blob) files.push({ role, blob });
    }
  }
  if (!files.length && !post.text) return undefined;
  // The cover goes last, so the original and extras stay in order.
  files.sort((a, b) => (a.role === "cover") - (b.role === "cover"));
  const details = { site: post.site, ...(post.handle ? { handle: post.handle } : {}), ...(post.postedAt ? { postedAt: post.postedAt } : {}) };
  return { what: "post", message: { ...save("post", post.author, post.address, post.text), post: details }, files };
}

async function preparePDF(url, title, pageURL) {
  const blob = await download(url, pageURL);
  if (!blob) throw new SaveError("download", `Could not download ${url.slice(0, 200)}`);
  return { what: "PDF", message: save("file", title || fileName(url), pageURL), files: [{ role: "original", blob }] };
}

async function captureTab(tabId) {
  try {
    return await captureBlob(tabId, { format: "jpeg", quality: 85 });
  } catch {
    return undefined;
  }
}

function isPDF(url) {
  try {
    return new URL(url).pathname.toLowerCase().endsWith(".pdf");
  } catch {
    return false;
  }
}

function fileName(url) {
  try {
    const name = decodeURIComponent(new URL(url).pathname.split("/").pop() ?? "");
    return name.replace(/\.pdf$/i, "");
  } catch {
    return "";
  }
}

// MARK: - Video sites

// A page on these sites can change to another video without loading again, leaving the details in it
// behind, so the site is asked instead.
const EMBEDS = [
  [/^(www\.|m\.)?youtube\.com$|^youtu\.be$/, (url) => `https://www.youtube.com/oembed?format=json&url=${encodeURIComponent(url)}`],
  [/^(www\.)?vimeo\.com$/, (url) => `https://vimeo.com/api/oembed.json?url=${encodeURIComponent(url)}`],
  [/^(www\.)?tiktok\.com$/, (url) => `https://www.tiktok.com/oembed?url=${encodeURIComponent(url)}`],
  [/^(www\.)?loom\.com$/, (url) => `https://www.loom.com/v1/oembed?url=${encodeURIComponent(url)}`],
];

async function oEmbed(pageURL) {
  let host;
  try {
    host = new URL(pageURL).hostname;
  } catch {
    return undefined;
  }
  const endpoint = EMBEDS.find(([pattern]) => pattern.test(host))?.[1];
  if (!endpoint) return undefined;
  try {
    const response = await fetch(endpoint(pageURL));
    if (!response.ok) return undefined;
    const details = await response.json();
    const pictures = [];
    // YouTube's largest picture, which isn't in its answer.
    const youtube = details.thumbnail_url?.match(/^(https:\/\/i\.ytimg\.com\/vi\/[^/]+\/)/);
    if (youtube) pictures.push(`${youtube[1]}maxresdefault.jpg`);
    if (details.thumbnail_url) pictures.push(details.thumbnail_url);
    return { title: typeof details.title === "string" ? details.title : "", pictures };
  } catch {
    return undefined;
  }
}

export function withTextFragment(pageURL, text) {
  let url;
  try {
    url = new URL(pageURL);
  } catch {
    return pageURL;
  }
  if (!url.protocol.startsWith("http")) return pageURL;
  const words = [...new Intl.Segmenter(undefined, { granularity: "word" }).segment(text)].filter((each) => each.isWordLike);
  const encode = (part) => encodeURIComponent(part.replace(/\s+/g, " ").trim()).replace(/-/g, "%2D");
  let directive;
  if (words.length <= 8) {
    directive = `text=${encode(text)}`;
  } else {
    const start = text.slice(0, words[3].index + words[3].segment.length);
    const end = text.slice(words.at(-4).index);
    directive = `text=${encode(start)},${encode(end)}`;
  }
  const fragment = url.hash.slice(1).split(":~:")[0];
  url.hash = `${fragment}:~:${directive}`;
  return url.href;
}

// MARK: - In the page

// These are copied into the page, so they can't use anything outside themselves.

function describePage() {
  const content = (selector) => document.querySelector(selector)?.getAttribute("content")?.trim();
  const absolute = (url) => {
    try {
      return new URL(url, document.baseURI).href;
    } catch {
      return null;
    }
  };
  const pictures = ['meta[property="og:image:secure_url"]', 'meta[property="og:image"]', 'meta[name="og:image"]', 'meta[name="twitter:image"]', 'meta[property="twitter:image"]', 'meta[name="twitter:image:src"]']
    .map(content)
    .filter(Boolean)
    .map(absolute)
    .filter((url) => url?.startsWith("http"));
  const size = (link) => Math.max(0, ...[...link.sizes].map((each) => (each === "any" ? 512 : parseInt(each, 10) || 0)));
  const icons = [...document.querySelectorAll('link[rel~="icon" i], link[rel="apple-touch-icon" i]')]
    .filter((link) => link.href.startsWith("http") || link.href.startsWith("data:"))
    .sort((a, b) => size(b) - size(a))
    .map((link) => link.href);
  icons.push(new URL("/favicon.ico", location.href).href);
  const title = content('meta[property="og:title"]') || document.title.trim();
  return {
    title,
    pictures: [...new Set(pictures)],
    icons: [...new Set(icons)],
    isPDF: document.contentType === "application/pdf",
    structuredData: [...document.querySelectorAll('script[type="application/ld+json" i]')].slice(0, 20).map((each) => each.textContent.slice(0, 200_000)),
    meta: Object.fromEntries(
      [...document.querySelectorAll("meta[property], meta[name]")]
        .map((each) => [(each.getAttribute("property") || each.getAttribute("name")).toLowerCase(), each.getAttribute("content") ?? ""])
        .filter(([name, content]) => content && /^(og:(type|site_name|price:)|product:|video:release_date)/.test(name))
        .reverse() // The first of each wins.
        .slice(-50),
    ),
    selection: getSelection()?.toString().trim() ?? "",
  };
}

function describeVideo(url) {
  const video = [...document.querySelectorAll("video")].find((each) => each.currentSrc === url || each.src === url);
  if (!video) return null;
  if (video.poster) return video.poster;
  if (!video.videoWidth) return null;
  try {
    // The frame on screen, unless the video is from a site that doesn't allow it.
    const canvas = document.createElement("canvas");
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    canvas.getContext("2d").drawImage(video, 0, 0);
    return canvas.toDataURL("image/jpeg", 0.85);
  } catch {
    return null;
  }
}

function linkText(url) {
  const link = [...document.links].find((each) => each.href === url);
  const text = (link?.textContent ?? "").replace(/\s+/g, " ").trim();
  return text.length > 1 && text !== url ? text : (link?.title ?? "");
}

function describeSelection() {
  return { text: getSelection()?.toString() ?? "" };
}

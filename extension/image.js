import { SaveError } from "./somewhere.js";

/** The image that was clicked, at the largest size the page offers, and what to call it. */
export async function loadImage(tabId, { imageURL, frameId, pageURL }) {
  const target = { tabId, frameIds: [frameId] };
  const found = await run(target, describeImage, [imageURL]);
  const largest = found?.largest;

  if (largest && largest !== imageURL) {
    const blob = await download(largest, pageURL);
    if (blob) return { blob, title: found.alt };
  }
  const blob =
    (await download(imageURL, pageURL)) ??
    // Only the page can read these: images it made itself, or ones only it is let in to see.
    (await fromDataURL(await run(target, readInPage, [imageURL])));
  if (!blob) throw new SaveError("download", `Could not download ${imageURL.slice(0, 200)}`);
  return { blob, title: found?.alt };
}

/** `world` is "MAIN" for what only the page's own scripts can see. */
export async function run(target, func, args = [], world = "ISOLATED") {
  try {
    const [injection] = await chrome.scripting.executeScript({ target, func, args, world });
    return injection?.result ?? undefined;
  } catch {
    return undefined;
  }
}

async function fromDataURL(url) {
  return url ? (await fetch(url)).blob() : undefined;
}

/** The file at `url`, as the page would get it, or `undefined` when there is only an error or sign-in page. */
export async function download(url, pageURL) {
  if (url.startsWith("blob:")) return undefined;
  if (url.startsWith("data:")) return fromDataURL(url);
  const opened = await openFile(url, pageURL);
  if (!opened) return undefined;
  try {
    const blob = await opened.response.blob();
    return blob.size > 0 ? blob : undefined;
  } catch {
    return undefined;
  } finally {
    await opened.finish();
  }
}

/**
 * Starts loading `url` without reading it, for files too long to hold in memory. Call `finish` once
 * the body has been read.
 */
export async function openFile(url, pageURL) {
  if (!/^(https?|file):/.test(url)) return undefined;
  const finish = await sendReferrer(url, pageURL);
  try {
    const response = await fetch(url, { credentials: "include" });
    // A sign-in or error page in place of the file.
    if (response.ok && response.body && !response.headers.get("content-type")?.startsWith("text/html")) {
      return { response, finish };
    }
  } catch {
    // Not allowed, or not there.
  }
  await finish();
  return undefined;
}

// MARK: - Referrer

// Many image sites only answer when the request says which site the image is on, as the page's own
// requests do. A short-lived rule adds that to Somewhere's request, and to no one else's.

/** Rules left behind if Chrome stopped the extension during a download. */
const cleared = chrome.declarativeNetRequest
  .getSessionRules()
  .then((rules) => chrome.declarativeNetRequest.updateSessionRules({ removeRuleIds: rules.map((rule) => rule.id) }))
  .catch(() => {});
let nextRule = 1;

async function sendReferrer(url, pageURL) {
  const page = URL.canParse(pageURL) ? new URL(pageURL) : null;
  if (!page?.protocol.startsWith("http")) return async () => {};
  await cleared;
  const id = nextRule++;
  try {
    await chrome.declarativeNetRequest.updateSessionRules({
      addRules: [
        {
          id,
          action: {
            type: "modifyHeaders",
            // Only the site, which is what Chrome itself sends to other sites.
            requestHeaders: [{ header: "referer", operation: "set", value: `${page.origin}/` }],
          },
          condition: {
            requestDomains: [new URL(url).hostname],
            initiatorDomains: [chrome.runtime.id],
            resourceTypes: ["xmlhttprequest"],
          },
        },
      ],
    });
  } catch {
    return async () => {};
  }
  return () => chrome.declarativeNetRequest.updateSessionRules({ removeRuleIds: [id] });
}

// MARK: - In the page

// These two are copied into the page, so they can't use anything outside themselves.

function describeImage(url) {
  const image = [...document.images].find((each) => each.currentSrc === url || each.src === url);
  if (!image) return null;

  const candidates = (srcset) =>
    [...srcset.matchAll(/(\S*[^,\s])(?:\s+([\d.]+)([wx]))?\s*(?:,|$)/g)].map((match) => ({
      url: new URL(match[1], document.baseURI).href,
      size: Number(match[2] ?? 1),
    }));
  // Other sets in a <picture> can hold another crop, so only the one being shown is used.
  const sources = image.parentElement?.matches("picture") ? image.parentElement.querySelectorAll("source[srcset]") : [];
  let largest = null;
  for (const srcset of [...sources, image].map((each) => each.srcset)) {
    try {
      const set = candidates(srcset);
      if (!set.some((each) => each.url === image.currentSrc)) continue;
      largest = set.reduce((best, each) => (each.size > best.size ? each : best)).url;
      break;
    } catch {
      // Not a list of addresses.
    }
  }
  return { alt: image.alt.trim(), largest };
}

async function readInPage(url) {
  try {
    const response = await fetch(url);
    const blob = response.ok ? await response.blob() : null;
    // Not a sign-in or error page sent in place of the picture.
    if (blob?.size && !blob.type.startsWith("text/html")) {
      return await new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result);
        reader.onerror = reject;
        reader.readAsDataURL(blob);
      });
    }
  } catch {
    // Not allowed; what is on screen may still be.
  }
  try {
    const image = [...document.images].find((each) => each.currentSrc === url || each.src === url);
    const canvas = document.createElement("canvas");
    canvas.width = image.naturalWidth;
    canvas.height = image.naturalHeight;
    canvas.getContext("2d").drawImage(image, 0, 0);
    return canvas.toDataURL("image/png");
  } catch {
    return null;
  }
}

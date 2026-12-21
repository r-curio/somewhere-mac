import { run } from "./image.js";

/** More than any of these sites shows in one post. */
const MAX_MEDIA = 10;

/**
 * A post's author, words, date and photos or video, or `null` when the address isn't a post or it
 * can't be read, so it is saved as a link instead. X, Reddit, Bluesky and Hacker News are asked
 * directly. Instagram, Threads and LinkedIn are read from the open page, when there is one.
 *
 * `media` is `[{ url, isVideo }]`, best first.
 */
export async function readPost(pageURL, tabId) {
  let url;
  try {
    url = new URL(pageURL);
  } catch {
    return null;
  }
  const host = url.hostname.replace(/^(www|m|mobile|old|new)\./, "");
  let post;
  for (const reader of [readX, readReddit, readBluesky, readHackerNews]) {
    try {
      post = await reader(host, url, tabId);
    } catch (error) {
      // Refused or changed. The open page may still say enough.
      console.warn("Somewhere could not ask for the post", error);
      post = null;
    }
    if (post !== undefined) break;
  }
  if (!post && tabId !== undefined) {
    try {
      post = await readFromPage(host, url, tabId);
    } catch {
      post = null;
    }
  }
  if (!post || (!post.text && !post.media.length)) return null;
  return {
    ...post,
    // The same post is found again however its address was shared, with whatever query or photo number.
    address: post.address ?? `${url.origin}${url.pathname}`,
    text: post.text.trim().slice(0, 100_000),
    media: post.media.slice(0, MAX_MEDIA),
  };
}

async function json(address, credentials = "omit") {
  const response = await fetch(address, { credentials });
  if (!response.ok) throw new Error(`${response.status} from ${new URL(address).hostname}`);
  return response.json();
}

// MARK: - X

async function readX(host, url, tabId) {
  if (host !== "x.com" && host !== "twitter.com") return undefined;
  const [, user, id] = url.pathname.match(/^\/([^/]+)\/status(?:es)?\/(\d+)/) ?? [];
  if (!id) return undefined;
  // The address X's own embeds use, with the token they make from the id.
  const token = ((Number(id) / 1e15) * Math.PI).toString(36).replace(/(0+|\.)/g, "");
  const tweet = await json(`https://cdn.syndication.twimg.com/tweet-result?id=${id}&lang=en&token=${token}`);
  if (!tweet?.user) return null;
  const media = (tweet.mediaDetails ?? []).map((each) => {
    if (each.type === "photo") return { url: `${each.media_url_https}?name=orig`, isVideo: false };
    const best = (each.video_info?.variants ?? [])
      .filter((variant) => variant.content_type === "video/mp4")
      .sort((a, b) => (b.bitrate ?? 0) - (a.bitrate ?? 0))[0];
    return best ? { url: best.url, isVideo: true, poster: each.media_url_https } : { url: each.media_url_https, isVideo: false };
  });
  const hasMedia = (tweet.mediaDetails ?? []).length > 0;
  // A long post comes back cut at 280 characters, with only the id of the rest. The open page shows it whole.
  const whole = tweet.note_tweet && tabId !== undefined ? await run({ tabId, frameIds: [0] }, wholePost, [id]) : undefined;
  return {
    site: "X",
    address: `https://x.com/${tweet.user.screen_name ?? user}/status/${id}`,
    author: tweet.user.name ?? "",
    handle: tweet.user.screen_name ? `@${tweet.user.screen_name}` : undefined,
    // X ends a post that has photos with a link to them, which are saved themselves.
    text: whole || decoded(hasMedia ? (tweet.text ?? "").replace(/\s*https:\/\/t\.co\/\w+\s*$/, "") : (tweet.text ?? "")),
    postedAt: tweet.created_at,
    media,
  };
}

// Copied into the page, so it can't use anything outside itself.
function wholePost(id) {
  for (const article of document.querySelectorAll("article")) {
    const own = [...article.querySelectorAll("a[href*='/status/'] time")].some((time) =>
      time.closest("a").getAttribute("href").match(/\/status\/(\d+)/)?.[1] === id);
    if (!own) continue;
    // Cut short in a timeline, where X offers "Show more". The short text is as good then.
    if (article.querySelector("[data-testid='tweet-text-show-more-link']")) return undefined;
    const words = article.querySelector("[data-testid='tweetText']");
    if (!words) return undefined;
    // X draws emoji as pictures, which innerText leaves out.
    const copy = words.cloneNode(true);
    for (const emoji of copy.querySelectorAll("img[alt]")) emoji.replaceWith(emoji.alt);
    copy.style.position = "fixed";
    copy.style.opacity = "0";
    document.body.append(copy);
    const text = copy.innerText.trim();
    copy.remove();
    return text || undefined;
  }
  return undefined;
}

// MARK: - Reddit

async function readReddit(host, url) {
  let id;
  if (host === "redd.it") id = url.pathname.slice(1);
  else if (host === "reddit.com") id = url.pathname.match(/\/comments\/([a-z0-9]+)/i)?.[1];
  if (!id) return undefined;
  // Reddit often only answers people who are signed in.
  const listing = await json(`https://www.reddit.com/comments/${id}.json?raw_json=1&limit=1`, "include");
  const post = listing?.[0]?.data?.children?.[0]?.data;
  if (!post) return null;
  const media = [];
  if (post.is_gallery && post.media_metadata) {
    for (const { media_id } of post.gallery_data?.items ?? []) {
      const found = post.media_metadata[media_id]?.s;
      const address = found?.u ?? found?.gif;
      if (address) media.push({ url: address, isVideo: false });
    }
  } else if (post.secure_media?.reddit_video?.fallback_url) {
    // Reddit keeps the sound apart, so the video is silent.
    media.push({ url: post.secure_media.reddit_video.fallback_url, isVideo: true, poster: post.preview?.images?.[0]?.source?.url });
  } else if (/\.(jpe?g|png|gif|webp)$/i.test(post.url ?? "")) {
    media.push({ url: post.url, isVideo: false });
  } else if (post.preview?.images?.[0]?.source?.url && post.post_hint === "image") {
    media.push({ url: post.preview.images[0].source.url, isVideo: false });
  }
  return {
    site: "Reddit",
    address: post.permalink ? `https://www.reddit.com${post.permalink}` : `https://www.reddit.com/comments/${id}/`,
    author: post.author ? `u/${post.author}` : "",
    handle: post.subreddit_name_prefixed,
    text: [post.title, post.selftext].filter(Boolean).join("\n\n"),
    postedAt: post.created_utc ? new Date(post.created_utc * 1000).toISOString() : undefined,
    media,
  };
}

// MARK: - Bluesky

async function readBluesky(host, url) {
  if (host !== "bsky.app") return undefined;
  const [, actor, rkey] = url.pathname.match(/^\/profile\/([^/]+)\/post\/([^/]+)/) ?? [];
  if (!actor) return undefined;
  const api = "https://public.api.bsky.app/xrpc";
  const did = actor.startsWith("did:") ? actor : (await json(`${api}/com.atproto.identity.resolveHandle?handle=${encodeURIComponent(actor)}`)).did;
  const uri = `at://${did}/app.bsky.feed.post/${rkey}`;
  const post = (await json(`${api}/app.bsky.feed.getPosts?uris=${encodeURIComponent(uri)}`)).posts?.[0];
  if (!post) return null;
  const embed = post.embed?.media ?? post.embed;
  const media = [];
  for (const image of embed?.images ?? []) media.push({ url: image.fullsize, isVideo: false });
  // Bluesky's videos come as a stream in pieces, which can't be saved, so the still stands in.
  if (embed?.thumbnail) media.push({ url: embed.thumbnail, isVideo: false });
  if (embed?.external?.thumb) media.push({ url: embed.external.thumb, isVideo: false });
  return {
    site: "Bluesky",
    address: `https://bsky.app/profile/${actor}/post/${rkey}`,
    author: post.author?.displayName || post.author?.handle || "",
    handle: post.author?.handle ? `@${post.author.handle}` : undefined,
    text: post.record?.text ?? "",
    postedAt: post.record?.createdAt,
    media,
  };
}

// MARK: - Hacker News

async function readHackerNews(host, url) {
  if (host !== "news.ycombinator.com" || url.pathname !== "/item") return undefined;
  const id = url.searchParams.get("id");
  if (!/^\d+$/.test(id ?? "")) return undefined;
  const item = await json(`https://hacker-news.firebaseio.com/v0/item/${id}.json`);
  if (!item || item.deleted || item.dead) return null;
  return {
    site: "Hacker News",
    address: `https://news.ycombinator.com/item?id=${id}`,
    author: item.by ?? "",
    text: [item.title, item.url, plainText(item.text ?? "")].filter(Boolean).join("\n\n"),
    postedAt: item.time ? new Date(item.time * 1000).toISOString() : undefined,
    media: [],
  };
}

/** Hacker News writes its posts in a little HTML. */
function plainText(html) {
  return decoded(
    html
      .replace(/<p>/gi, "\n\n")
      .replace(/<br\s*\/?>/gi, "\n")
      .replace(/<[^>]+>/g, ""),
  ).trim();
}

/** "&amp;" and the like, which X and Hacker News leave in their words. */
function decoded(text) {
  const names = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " };
  return text.replace(/&(?:#x([0-9a-f]{1,6})|#(\d{1,7})|([a-z]+));/gi, (whole, hex, decimal, name) => {
    try {
      if (hex) return String.fromCodePoint(parseInt(hex, 16));
      if (decimal) return String.fromCodePoint(Number(decimal));
    } catch {
      return whole;
    }
    return names[name.toLowerCase()] ?? whole;
  });
}

// MARK: - From the page

const PAGE_SITES = {
  "instagram.com": { site: "Instagram", isPost: (path) => /^\/(?:[^/]+\/)?(p|reel|reels|tv)\/[^/]+/.test(path) },
  "threads.net": { site: "Threads", isPost: (path) => /^\/@[^/]+\/post\/[^/]+/.test(path) },
  "threads.com": { site: "Threads", isPost: (path) => /^\/@[^/]+\/post\/[^/]+/.test(path) },
  "linkedin.com": { site: "LinkedIn", isPost: (path) => /^\/(posts|feed\/update)\//.test(path) },
  // Asked directly first. These are for when that is refused.
  "reddit.com": { site: "Reddit", isPost: (path) => /\/comments\/[a-z0-9]+/i.test(path) },
  "x.com": { site: "X", isPost: (path) => /^\/[^/]+\/status\/\d+/.test(path) },
  "twitter.com": { site: "X", isPost: (path) => /^\/[^/]+\/status\/\d+/.test(path) },
  "bsky.app": { site: "Bluesky", isPost: (path) => /^\/profile\/[^/]+\/post\//.test(path) },
};

async function readFromPage(host, url, tabId) {
  const known = PAGE_SITES[host];
  if (!known?.isPost(url.pathname)) return undefined;
  const page = await run({ tabId, frameIds: [0] }, describePost);
  if (!page?.title && !page?.description) return null;
  const media = [
    ...page.videos.map((address) => ({ url: address, isVideo: true, poster: page.images[0] })),
    ...page.images.map((address) => ({ url: address, isVideo: false })),
  ];
  // Only the photo when there is a video too: it is the video's poster.
  const kept = page.videos.length ? media.slice(0, page.videos.length) : media;
  return { site: known.site, ...words(known.site, page), postedAt: page.publishedAt, media: kept };
}

/** Each site words its tags its own way. */
function words(site, { title = "", description = "" }) {
  const quoted = (text) => text.match(/[“"]([\s\S]*)[”"]\.?\s*$/)?.[1];
  if (site === "Instagram") {
    // "Jane Doe on Instagram: "caption"" and "12 likes, 3 comments - janedoe on May 1, 2026: "caption"."
    const author = title.match(/^(.+?) on Instagram/)?.[1] ?? "";
    const handle = description.match(/ - ([\w.]+) on /)?.[1];
    return { author, handle: handle ? `@${handle}` : undefined, text: quoted(title) ?? quoted(description) ?? "" };
  }
  if (site === "Threads") {
    // "Jane Doe (@janedoe) on Threads"
    const [, author, handle] = title.match(/^(.+?) \((@[\w.]+)\)/) ?? [];
    return { author: author ?? title, handle, text: description };
  }
  if (site === "Reddit") {
    // "The post's title : r/pics"
    const [, heading, community] = title.match(/^([\s\S]+?) : (r\/\w+)$/) ?? [];
    return { author: "", handle: community, text: [heading ?? title, description].filter(Boolean).join("\n\n") };
  }
  if (site === "LinkedIn") {
    // "The start of the post | Jane Doe | 12 comments"
    const parts = title.split(" | ");
    return { author: parts.length > 1 ? parts[1] : "", text: description || parts[0] };
  }
  // X: "Jane Doe on X: "words"", Bluesky: "Jane Doe (@jane.bsky.social)"
  const [, author, handle] = title.match(/^(.+?) (?:\((@[\w.:-]+)\)|on X)/) ?? [];
  return { author: author ?? title, handle, text: quoted(description) ?? description };
}

// Copied into the page, so it can't use anything outside itself.
function describePost() {
  const all = (name) =>
    [...document.querySelectorAll(`meta[property="${name}"], meta[name="${name}"]`)].map((each) => each.getAttribute("content")?.trim()).filter(Boolean);
  const web = (list) => [...new Set(list)].filter((each) => each.startsWith("https://"));
  return {
    title: all("og:title")[0] ?? "",
    description: all("og:description")[0] ?? "",
    images: web(all("og:image")),
    videos: web([...all("og:video:secure_url"), ...all("og:video")]),
    publishedAt: all("article:published_time")[0],
  };
}

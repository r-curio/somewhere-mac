import { run } from "./image.js";

/** More than any of these sites shows in one post. */
const MAX_MEDIA = 10;

/**
 * A post's author, words, date and photos or video, or `null` when the address isn't a post or it
 * can't be read, so it is saved as a link instead. X, Reddit, Bluesky and Hacker News are asked
 * directly. Instagram, Threads and LinkedIn are read from the open page, when there is one.
 *
 * `isOpen` says the tab is at `pageURL`. Otherwise the tab only has a link to it, so what the page says
 * about itself is about something else.
 *
 * `media` is `[{ url, isVideo }]`, best first.
 */
export async function readPost(pageURL, tabId, { isOpen = false } = {}) {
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
  // X refuses its embeds at times, but the post is on screen, in a timeline too.
  if (!post && tabId !== undefined) post = await readXOnScreen(host, url, tabId);
  if (!post && tabId !== undefined && isOpen) {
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

/** The `user` and `id` in a post's address, or nothing when it isn't one. */
function xAddress(host, url) {
  if (host !== "x.com" && host !== "twitter.com") return {};
  const [, user, id] = url.pathname.match(/^\/([^/]+)\/status(?:es)?\/(\d+)/) ?? [];
  return { user, id };
}

async function readX(host, url, tabId) {
  const { user, id } = xAddress(host, url);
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
  const shown = tweet.note_tweet && tabId !== undefined ? await postOnScreen(tabId, id) : undefined;
  // Cut short in a timeline too, where X offers "Show more". The short text is as good then.
  const whole = shown?.isCut ? undefined : shown?.text;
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

async function readXOnScreen(host, url, tabId) {
  const { user, id } = xAddress(host, url);
  if (!id) return null;
  const shown = await postOnScreen(tabId, id);
  if (!shown) return null;
  // What a page says is never trusted to be X's own.
  const isX = (address) => URL.canParse(address ?? "") && /^https:\/\/(pbs|video)\.twimg\.com$/.test(new URL(address).origin);
  const media = shown.media.flatMap(({ video, picture }) => {
    if (isX(video)) return [{ url: video, isVideo: true, poster: isX(picture) ? picture : undefined }];
    return isX(picture) ? [{ url: picture, isVideo: false }] : [];
  });
  const name = shown.handle?.slice(1) ?? user;
  return {
    site: "X",
    address: `https://x.com/${name}/status/${id}`,
    author: shown.author,
    handle: shown.handle,
    text: shown.text,
    postedAt: postedAt(id),
    media,
  };
}

/** X's numbers have held when they were made, in milliseconds, since late 2010. */
function postedAt(id) {
  const number = BigInt(id);
  return number > 30_000_000_000n ? new Date(Number((number >> 22n) + 1_288_834_974_657n)).toISOString() : undefined;
}

/** In the page's own world, since only X's scripts know where its videos are. */
function postOnScreen(tabId, id) {
  return run({ tabId, frameIds: [0] }, describeXPost, [id], "MAIN");
}

// Copied into the page, so it can't use anything outside itself.
export async function describeXPost(id) {
  // X has more than one design, so this leans on what they share: links to the post and its author.
  const link = [...document.querySelectorAll(`a[href*='/status/${id}']`)].find((each) => new RegExp(`^/\\w+/status/${id}$`).test(each.getAttribute("href")));
  // A post quoted inside another is a block of its own, which acts as a link.
  const POST = "article, [role='link']:not(a)";
  // A link laid over a whole post is beside it, not in it.
  const post = link?.parentElement.querySelector(":scope > article") ?? link?.closest(POST);
  if (!post) return null;
  const own = (selector) => [...post.querySelectorAll(selector)].filter((each) => each.closest(POST) === post);

  // A long post's "Show more" opens the rest in place, as only then does X send it.
  // Not the older design's link, which leaves for the post's own page.
  const more = () => own("div[lang] button");
  if (more().length) {
    more()[0].click();
    for (let waited = 0; waited < 3000 && more().length; waited += 100) await new Promise((done) => setTimeout(done, 100));
  }

  const read = (element) => {
    if (!element) return "";
    // X draws emoji as pictures, which innerText leaves out.
    const copy = element.cloneNode(true);
    for (const emoji of copy.querySelectorAll("img[alt]")) emoji.replaceWith(emoji.alt);
    // "Show more"
    for (const button of copy.querySelectorAll("button")) button.remove();
    copy.style.position = "fixed";
    copy.style.opacity = "0";
    // Kept whole, where X cuts long posts off after a few lines.
    copy.style.webkitLineClamp = "none";
    document.body.append(copy);
    const text = copy.innerText.trim();
    copy.remove();
    return text;
  };

  /** The largest MP4 of a video, found by its number in what X's page was drawn from. */
  const videoFile = (element, number) => {
    const found = new Set();
    const seen = new WeakSet();
    let left = 50_000;
    const search = (root) => {
      const queue = [[root, 0]];
      for (let next = 0; next < queue.length && left > 0; next += 1) {
        const [value, depth] = queue[next];
        left -= 1;
        if (typeof value === "string") {
          // Not the MP4s under "/0/0/", which are only the first piece of a stream.
          if (value.startsWith("https://video.twimg.com/") && value.includes(`/${number}/`) && /\/vid\/(\w+\/)?\d+x\d+\/[^/]+\.mp4(\?|$)/.test(value)) found.add(value);
        } else if (value && typeof value === "object" && depth < 14 && !seen.has(value) && !(value instanceof Node) && value !== window) {
          seen.add(value);
          for (const key of Object.keys(value)) {
            // React's own links lead to the whole page.
            if (key.startsWith("_")) continue;
            try {
              queue.push([value[key], depth + 1]);
            } catch {
              // Not to be read.
            }
          }
        }
      }
    };
    const keyOf = (each) => Object.keys(each).find((key) => key.startsWith("__reactFiber$"));
    // X's player adds the video itself, so the first thing React drew is around it.
    let drawn = element;
    while (drawn && !keyOf(drawn)) drawn = drawn.parentElement;
    for (let fiber = drawn?.[keyOf(drawn)], level = 0; fiber && level < 80 && !found.size; fiber = fiber.return, level += 1) {
      search(fiber.memoizedProps);
    }
    const size = (address) => {
      const [, width, height] = address.match(/\/(\d+)x(\d+)\//) ?? [];
      return width * height || 0;
    };
    return [...found].sort((a, b) => size(b) - size(a))[0];
  };

  const media = new Map();
  for (const element of own("video, img")) {
    const picture = element.matches("video") ? element.poster : element.src;
    if (!picture?.startsWith("https://pbs.twimg.com/")) continue;
    const { pathname } = new URL(picture);
    if (media.get(pathname)?.video) continue;
    const gif = pathname.match(/^\/tweet_video_thumb\/([\w-]+)/)?.[1];
    const number = pathname.match(/^\/(?:ext_tw_video_thumb|amplify_video_thumb)\/(\d+)\//)?.[1];
    if (gif) media.set(pathname, { video: `https://video.twimg.com/tweet_video/${gif}.mp4`, picture });
    else if (number) media.set(pathname, { video: videoFile(element, number), picture });
    else if (pathname.startsWith("/media/")) {
      const largest = new URL(picture);
      largest.searchParams.set("name", "orig");
      media.set(pathname, { picture: largest.href });
    }
  }

  const handle = link.getAttribute("href").split("/")[1];
  // A quoted post's author isn't a link. Some people's names are their handles.
  const names = [...own(`a[href='/${handle}' i]`), ...own("[dir='auto']:not([lang])")].map(read).filter(Boolean);
  return {
    author: names.find((name) => name.toLowerCase() !== `@${handle}`.toLowerCase()) ?? names[0] ?? "",
    handle: `@${handle}`,
    text: read(own("[data-testid='tweetText'], div[lang]")[0]),
    isCut: own("[data-testid='tweet-text-show-more-link'], div[lang] button").length > 0,
    media: [...media.values()],
  };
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

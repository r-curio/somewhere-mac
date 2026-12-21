# Somewhere v1 spec

Updated 2026-12-21.

Somewhere is a calm Mac library for visual inspiration and the things you find along the way. It collects like Eagle, looks and feels like Resurf, has AI that runs on your Mac, and you pay once.

**Goal:** about $500 a month (roughly 14–23 sales a month), sustained, with low maintenance.

**Build size:** about 7–9 weeks for the Mac app.

## Positioning

> Everything that catches your eye, kept in one calm place. AI that runs on your Mac. Pay once.

| | Eagle | Resurf | mymind | **Somewhere v1** |
|---|---|---|---|---|
| Focus | Professional asset library | Knowledge base, reader, agents | Private visual memory | **Visual inspiration** |
| Feel | Dense professional tool | Calm, white | Calm | **Calm, Japanese-minimal** |
| Colour search | ✅ | Colour filters | ✅ | ✅ |
| AI | Your own key, plugins | Your own key or Ollama | Their servers, paid tiers | **On your Mac, no key** |
| iPhone | No app | Free app | ✅ | Free capture app (v1.1) |
| Price | $34.95 one-time | $39 one-time | $79–129/yr | $39 one-time, every feature |

**How Somewhere compares**
- **Eagle:** calmer and simpler, AI that needs no setup, quotes and links beside images, and an iPhone app on the way.
- **Resurf:** built around visual collecting, and its AI works without a key.
- **mymind:** pay once, not every year, with every feature included.

## What v1 saves

- **Images:** photos, saved web images, dragged-in files
- **Screenshots:** a region capture from a global shortcut
- **GIFs and videos:** they play in the grid. GIFs and pictures are capped at about 100 MB; videos have no size limit.
- **Links:** shown as a visual card with the lead image and title, from page metadata. No article reader.
- **PDFs:** the whole file, with its first page as the cover
- **Social posts:** author, text and photos, and video where the site allows it
- **Products, books, films and recipes:** a link card with the details that matter, such as price and shop
- **Colours:** a swatch from a hex code or picked off a page
- **Quotes:** selected text from any app, shown as a typographic card with its source
- **Short notes:** typed into the capture panel

## Capture

- **Global shortcut for the capture panel.** Paste, drop a file or type a note.
- **Global shortcut for a screen-region screenshot.**
- **Global shortcut to save the current browser page** (URL, title and lead image), using macOS Automation. Mostly for Safari, since Chrome has the extension.
- **Global shortcut to save selected text as a quote card.** Also in the Services menu.
- **Drag and drop** onto the menu bar icon or the main window. Images dragged from a browser keep their source URL.
- **Paste** from the clipboard.
- **Chrome extension.** See below.

## Chrome extension

Chrome only for now. It sends saves straight to Somewhere on the same Mac, with no server or account, and works when Somewhere isn't open.

**How saving feels**
- **One step.** Click the toolbar button or press Cmd+Shift+S to save the page, or right-click an image, video, link or selected text and choose "Save to Somewhere".
- **It saves straight away.** Somewhere works out what it is, and it lands in Unsorted.
- **A small card confirms it.** A turning brushstroke accompanies “Saving to Somewhere”. On success, Wisp blinks and lifts the bookmark as the card says “Saved to Somewhere”. Add a tag or note there, or let the card fade away. Duplicates and failures have their own messages and skip the gesture.
- "Every image on this page" and screenshots are in the toolbar button's right-click menu.

**What it saves**
- **Images:** PNG, JPG, GIF, WebP, AVIF, HEIC, TIFF, BMP, ICO and SVG, at full size
- **Every image on a page:** picked from a grid
- **Screenshots:** an area, the visible page or the full page
- **Video files:** no size limit
- **YouTube, Vimeo, TikTok, Twitch and Loom:** link, title and thumbnail. On YouTube video pages and links, **Save YouTube video to Somewhere** downloads a single video as an MP4 for offline playback when the local download tools are installed.
- **PDFs:** the whole file
- **Selected text:** a quote with a link back to its place on the page, or its page number in a PDF where Chrome gives it
- **Pages and links:** title, site and lead image, or a page screenshot when there is no image
- **Products, books, films and recipes**
- **Colours**
- **Social posts:** X, Instagram, Reddit, Threads, Bluesky, LinkedIn and Hacker News. A post that can't be read is saved as a link.

**Left out:** audio, an article reader, and special cards for GitHub and Wikipedia (they save as ordinary links).

## Organising

- **Unsorted.** Everything you save lands here first, marked with the vermilion dot.
- **Sort with one key:** accept the suggested Space, pick a Space, keep it in All, or delete it.
- **Spaces** for projects and moods. An item can be in more than one Space.
- **Tags:** added by AI, editable by hand, with autocomplete.

## AI (on your Mac, on by default)

- **Titles and tags:** Apple Foundation Models for text, and Vision image labels for pictures.
- **Suggested Space:** shown in Unsorted, confirmed with one key.
- **Search by meaning:** on-device text and image embeddings (Core ML), stored in the local index.
- **"Similar" images:** shown in the item detail view, using the same embeddings.
- **Bring your own key:** optional. Choose any provider (OpenAI, Anthropic, Gemini, Mistral, OpenRouter) or local Ollama in the **AI** tab, for better titles and tags. Interface copy says "AI", never a provider name.
- **MCP server:** off by default. Read-only `find` and `read`, with a generic setup snippet.
- **Requirement:** Apple Foundation Models need macOS 26+ on Apple Silicon. On other Macs, AI features hide unless the user adds their own key.

## Finding

- **One search box** for words, meaning, colour, and text inside screenshots (OCR).
- **Colour search:** pick a swatch or paste a hex code. Palettes are extracted when an item is saved.
- **Filters:**
  - Type (image, screenshot, GIF, video, link, quote, note)
  - Orientation
  - Size
  - Source (app or website)
  - Date saved
  - Space and tag

## Library views

- **Gallery grid** (masonry): Unsorted, All, each Space, and filtered results.
- **Item detail:**
  - Large preview or video playback
  - Colour palette (click a swatch to search by that colour)
  - "Similar" items
  - Tags and Spaces
  - Source and date saved
  - Recognised text
- **Selection:** pick many items to add to a Space, tag or delete them.

## Data and sync

- **One folder per item:** the original file, a thumbnail and a JSON sidecar holding tags, Spaces, palette, source and AI fields.
- **A local SQLite index** holds full-text search, embeddings and filters. It's rebuilt from the files and never synced. Each device works out its own embeddings.
- **iCloud Drive sync.** Originals are write-once. Edits only touch each item's own sidecar.
- **Settings say plainly** what syncs and what stays local.

## Sales and updates

- Paddle checkout
- Offline-signed licence keys
- Sparkle for updates
- Direct download only; not on the Mac App Store in v1

## Cut from v1

- An article reader, read-later queue, highlights inside articles
- A daily view that brings old saves back (comes in v1.3)
- Importers (come in v1.3)
- Quick-preview with spacebar and a thumbnail size slider
- Find duplicates, ratings, annotations
- Extensions for browsers other than Chrome, command-line tool
- Audio, design files
- Shared or exported boards (export comes in v1.1)

## Releases after v1

| Release | Adds |
|---|---|
| v1.1 | Free iPhone app with share-sheet capture; export a Space as an image |
| v1.2 | Spacebar quick-preview and thumbnail size slider; find duplicates |
| v1.3 | Importers (Eagle, Pinterest, mymind, Raindrop); a daily view that brings old saves back |
| Later | Only what paying users ask for most |

## Look and feel

- **Resurf-esque:** a white page, lots of space, content first, serif headlines with a grey second line, one main action per screen.
- **Somewhere's own:**
  - Zen Old Mincho headlines, not Signifier
  - `--radius-sm` buttons, not black pills
  - Washi-warm neutrals
  - The vermilion dot only for items in Unsorted
  - [Wisp](../design/logo/README.md), an indigo ghost holding a vermilion bookmark
- **Rules:** everything in `design/design-rules.md` applies: no separators, no eyebrows, no explanatory subtext.

## Pricing

- **Mac:** $39, which includes 2 years of updates and keeps working forever. Renewal is $19 for 2 more years. Lifetime is $79.
- **Launch:** founder price $29, for the first 200 buyers or 2 weeks.
- **Trial:** 14 days with the full app.
- **iPhone:** free, capture only (v1.1).

## Build order (if time runs short, cut from the bottom)

1. Capture: the shortcuts, drag and paste, the menu bar
2. Library grid, Unsorted, Spaces and tags
3. Chrome extension, with link cards and quote cards
4. Files and iCloud sync
5. Colour search and filters
6. AI titles, tags and suggested Space
7. Search by meaning and "similar" images
8. Text inside screenshots (OCR)
9. Bring your own key and MCP

## How to tell it's working

- **Activation:** 20 or more items saved, Unsorted cleared at least once, and at least 1 Space made in the first week.
- **Business:**
  - 14–23 sales a month, sustained, by month 3.
  - About 30% of buyers renew by year 3.

## Before building: validate (1–2 weeks)

1. **Landing page.** Use the "Everything that catches your eye" positioning, and a 60-second video of screenshot capture, AI sorting and colour search. Offer a $29 founder pre-order through Paddle.
2. **Promote it** on X, r/macapps, design communities, and to mymind users.
3. **Pass:** 30+ paid pre-orders.

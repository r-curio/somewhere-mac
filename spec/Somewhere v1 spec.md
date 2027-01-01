# Somewhere v1 spec

Updated 2026-12-21.

Somewhere is a local-first personal internet archive. Collect visual references, posts, quotes, files and links in a native desktop app. Your library stays on your computer and works without an account or subscription.

**Current focus — Mac polish.** Finish the Swift and SwiftUI app before starting Windows development. Settle each interaction on Mac once, then use that build as the reference for the Windows port. Keep the product spec, design rules and tests in this repo while the Mac experience is changing.

**Goal** — about $500 a month from desktop sales, sustained, with low maintenance.

## Positioning

> Keep the things you find online in one visual library on your Mac. Pay once.

Be precise about what a save preserves. An imported PDF or downloaded video is a local copy. An ordinary bookmark keeps the URL and a preview when available. The live page can change or disappear.

## Roadmap

| Order | Product | Scope |
|---|---|---|
| 1 · Now | Mac v1 | Polish capture, browsing, organisation and retrieval. Make the local library reliable through edits, upgrades and restarts. |
| 2 · Next | Windows | Port the settled Mac experience to native C# and WinUI 3. Both apps work independently, offline, with the same library format. |
| 3 | Somewhere Sync | Offer optional paid sync between desktops. Keep local access available if a subscription ends. |
| 4 | Mobile | Native iOS and Android apps with share-sheet capture, browsing and search. |
| 5 | Web | Access a synced library from a browser. |

The desktop releases stand on their own. Defer the sync backend, mobile and web work until both desktop apps are ready. Self-hosting is outside this roadmap.

The following feature sections describe the Mac v1 target. See the [README](../README.md) for what works in the current build.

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

- **Unsorted.** Everything you save lands here first, with a count of what’s left to file.
- **Sort with one key:** accept the suggested Space, pick a Space, keep it in All, or delete it.
- **Spaces** for projects and moods. An item can be in more than one Space.
- **Tags:** added by AI, editable by hand, with autocomplete.

## AI (on your Mac, on by default)

- **Titles and tags:** Apple Foundation Models for text, and Vision image labels for pictures.
- **Summaries:** a sentence or two on what a link, PDF, post, or long quote or note says, shown beside the selected save, where it can be edited or removed.
- **Suggested Space:** shown in Unsorted, confirmed with one key. It comes from the filed saves most like it and from the names of the Spaces, using the embeddings in macOS. No suggestion when none is clearly ahead.
- **Automatic sorting:** off by default. Files a new save by itself when the suggested Space is almost certain, and leaves the rest in Unsorted with their suggestion. Only into Spaces that exist, and never what was saved before it was turned on. Sparkles show what AI filed, a filter lists it, and one click puts it back.
- **Search by meaning:** describe a picture or an article roughly and it appears. A model inside the app reads pictures, text, and the pages behind links, on the Mac, in any language. Intel Macs use the models in macOS, in English.
- **Similar saves:** shown beside the selected save, using the embeddings in macOS.
- **Bring your own key:** optional. Choose any provider (OpenAI, Anthropic, Gemini, Mistral, OpenRouter) or local Ollama in the **AI** tab, for titles, tags and summaries. Keys stay in the Keychain, only the words of new saves are sent, and never pictures. Interface copy says "AI", never a provider name.
- **MCP server:** off by default. Read-only `find` and `read`, with a generic setup snippet.
- **Requirement:** Apple Foundation Models need macOS 26+ on Apple Silicon. On other Macs, titles, tags and summaries need the user's own key or Ollama.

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

## Local library

- Store originals, attachments, item metadata and Spaces in the [library folder](../docs/library-format.md). Keep IDs stable and attachment filenames relative to each item.
- Rebuild the search index and embeddings on each device. Settings, shortcuts and collapsed Spaces stay device-specific.
- Mac v1 saves locally. [General settings](../Somewhere/Settings/Pages/GeneralSettings.swift) says so and opens the library folder. A feature gets its row in Settings when it works.
- Later, Somewhere Sync will carry library changes between devices. Define conflict handling, deletions, recovery and storage limits before offering the service. Sharing a file format alone does not resolve concurrent edits.

## Sales and updates

- Paddle checkout and offline-signed licence keys
- Sparkle updates for Mac
- Direct Mac download outside the Mac App Store for v1

## Outside Mac v1

Keep these ideas in the backlog without assigning them to a release.

- An article reader, read-later queue and highlights inside articles
- A daily view of older saves
- Importers for Eagle, Pinterest, mymind and Raindrop
- Quick preview with the spacebar and a thumbnail size slider
- A duplicate finder, ratings and annotations
- Extensions for browsers other than Chrome and a command-line tool
- Audio and design files
- Shared boards and exporting a Space as an image

## Look and feel

Follow the [design rules](../design/design-rules.md) for typography, spacing, themes, controls and motion. Keep saved content prominent, keep vermilion for Wisp’s bookmark and let [Wisp](../design/logo/README.md) acknowledge successful saves.

Every action answers where it happened, and nothing jumps when the layout changes. "Copy" becomes "Copied" on the button itself, and cards slide to make room. [Motion and feedback](../design/design-rules.md#motion-and-feedback) says which answer and which animation to use, and what stays instant.

## Planned pricing

- **Desktop** — $39 once for one licence covering Mac and Windows when available. Includes two years of updates. The purchased version keeps working afterward. The proposed renewal is $19 for two more years, with a $79 lifetime desktop option.
- **Mac launch** — $29 founder price for the first 200 buyers or two weeks, with a 14-day full trial.
- **Somewhere Sync** — target $4/month or $40/year. Confirm storage allowances and costs before launch. Desktop licences, including lifetime licences, cover the local apps. Sync is a separate, optional service.
- **Mobile and web** — the native mobile apps will be free. Web access will be included with Sync.

## Mac polish checklist

Work through the complete Mac experience before starting the port. Use the [Mac test suite](../SomewhereTests/) for regression coverage and a disposable library for manual checks. In a Debug build, use [the launch argument](../Somewhere/Library/LibraryLocation.swift) `-SomewhereFixtureItems 0` for an empty library or `-SomewhereFixtureItems 500` for a populated one.

- [ ] **Capture** — save from Chrome, shortcuts, paste and drag and drop. Check successful, duplicate, failed and partial saves, including what remains available offline.
- [ ] **Browse** — check empty, populated and large libraries, grid and detail views, previews, playback and keyboard navigation. Check themes, focus and Reduce Motion.
- [ ] **Organise and find** — move items from Unsorted into nested Spaces, edit tags and notes, filter and search, then trash and restore items. Check counts and selection after each change.
- [ ] **Motion and feedback** — press every button and menu item and see that it answers where it is. Open, close, fold, filter and delete, and see that nothing jumps. Repeat with Reduce Motion on, with VoiceOver and in a library of thousands of saves.
- [ ] **Keep data safe** — reopen the library after changes, read older sidecars and rebuild the index. Confirm originals, sources, notes and Space memberships survive.
- [ ] **Handle missing capabilities** — try denied capture permissions, unavailable AI, missing download tools and a disconnected network. Keep local browsing and editing usable.

## Windows port

Start only once the Mac workflows above are settled. Record the Mac commit or release used as the reference so Windows can follow a stable target. For each workflow, keep a screenshot or short recording, sample inputs and expected results alongside the relevant regression tests. Use made-up library content.

| Reproduce from Mac | Adapt for Windows |
|---|---|
| Gallery layout, card states, labels, themes, icons, Wisp motion, [motion and feedback](../design/design-rules.md#motion-and-feedback) | WinUI 3 controls, window behaviour, display scaling and accessibility |
| Capture actions, save feedback and duplicate handling | Shortcuts, system tray, clipboard, screenshots, notifications and permissions |
| [Chrome extension](../extension/) and [browser messages](../Somewhere/Browser/BrowserSession.swift) | Native messaging host registration and executable |
| [Library files](../docs/library-format.md), search behaviour, Space counts and Trash rules | Storage paths, local index, media playback and Recycle Bin integration |
| AI actions and [read-only MCP tools](../Somewhere/MCP/MCPTools.swift) | Available on-device models, credentials and app launch paths |

Port one complete workflow at a time. Replay the same inputs on both apps and compare what users see and what gets saved. For example, [saving the same file twice from Chrome](../SomewhereTests/BrowserTests.swift) should leave one active item and show duplicate feedback on the second save. After moving that item to Trash, saving it again should create a fresh item.

Verify file compatibility in both directions using the [library round-trip checks](../docs/library-format.md#desktop-compatibility). Document any intentional platform differences here. Keep each UI native and share the behaviour, assets, protocols and test cases.

## How to tell it's working

- **Activation:** 20 or more items saved, Unsorted cleared at least once, and at least 1 Space made in the first week.
- **Business:**
  - 14–23 sales a month, sustained, by month 3.
  - About 30% of buyers renew by year 3.

## Mac launch validation

1. **Landing page.** Show the Mac app in a 60-second video of capture, sorting and retrieval. Only demonstrate features available in the launch build. Offer a $29 founder pre-order through Paddle.
2. **Promote it** on X, r/macapps, design communities, and to mymind users.
3. **Pass:** 30+ paid pre-orders.

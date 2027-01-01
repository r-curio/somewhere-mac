# Somewhere

<img src="design/logo/somewhere-mark.svg" alt="Wisp, the little ghost with a red bookmark" width="96">

**Save to Somewhere** collects images, screenshots, GIFs, videos, PDFs, links, quotes, notes and colours in a visual library on your Mac. Right-click a post in Chrome or use a Mac shortcut. New saves go to **Unsorted** until you file them in Spaces.

Meet [Wisp](design/logo/README.md), the little ghost holding a red bookmark. [Watch a save](design/mascots/somewhere-loading.mp4) to see the loading ring give way to Wisp when your item lands.

## Library

Use **Filters** to show Type, Tags, Color and Spaces. Selecting more values in one group includes saves matching any of them. Adding another group narrows the results. **Add filter** includes Date saved, Source, Status, Has, Shape and Size.

Drag in the color picker to preview matches, then choose **Add color** to keep the shade. Click a swatch to toggle it directly. Click a space’s icon in the sidebar to choose its color and icon. Select a save to assign it to spaces or create a tag in Info, or right-click it and choose **Spaces** or **Tags** to search, tick several or create one. A picture’s menu can copy the picture or the text in it.

The library uses Daylight and sizes its grid to the window. It remembers your sort order and ignores earlier theme, layout and card size choices.

## Development roadmap

**Polish the native Mac app first.** This repo is the SwiftUI implementation and the reference for how Somewhere looks, behaves and stores a library. The library lives on your Mac and works without an account or a server. A saved link may still need the internet to open the original page.

Windows development starts once the Mac experience is settled. The native Windows app will follow the [Mac reference and porting checklist](spec/Somewhere%20v1%20spec.md#windows-port) and use the same [library format](docs/library-format.md). Optional paid sync, mobile apps and web access come later.

## Upgrading from Nen

1. Quit Nen and open Somewhere once. Your library, preferences and shortcuts stay in place. The app keeps its bundle ID and the [existing library location](docs/library-format.md#where-the-library-lives).
2. Reload the unpacked extension in `chrome://extensions` and refresh any open tabs. Opening Somewhere registers its new executable with the same Chrome native host.
3. If you use MCP, replace the old server command with the one in **Settings → AI**. You can keep your existing server entry.

For an existing checkout, update the Git remote with `git remote set-url origin git@github.com:r-curio/somewhere-mac.git`. Regenerate the Xcode project and open the new scheme below.

## Build locally

You need macOS 14 or later, Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is generated from `project.yml` and is not checked in.

```sh
brew install xcodegen uv
scripts/get-search-model
xcodebuild -downloadComponent MetalToolchain
xcodegen generate
open Somewhere.xcodeproj
```

`scripts/get-search-model` makes the model behind search by meaning, about 320 MB, in `Models/`, which is git-ignored. Run it once. Without it debug builds search as on Intel Macs, and release builds stop with an error. Xcode downloads the Metal toolchain once, to build the library that runs the model.

Run the `Somewhere` scheme. Somewhere opens its library window and shows in the Dock, with an icon in the menu bar for quick saves.

To build and run the tests from the command line:

```sh
xcodebuild test -project Somewhere.xcodeproj -scheme Somewhere -destination 'platform=macOS'
```

Run `xcodegen generate` again after pulling changes that add, move or remove files, or that change `project.yml`.

### Hot reload

`scripts/hot-reload` builds Somewhere, opens it with made-up items, and shows Swift edits in it about a second after each save, whichever editor saves them. Install [InjectionNext](https://github.com/johnno1962/InjectionNext/releases) in `/Applications` first; it doesn't need to be running.

- Add `@HotReload() private var hotReload` to a view to have it redraw by itself. The library window and its sidebar have it. Other views show the edit the next time they redraw.
- Changes to what is inside a function or a view's `body`, and to tokens and theme colours, show up live. Adding or removing a stored property, `@State` included, crashes the app. Stop it and run the script again. Do the same after adding a file.
- Mistakes in the code are printed in the terminal, and the app carries on with the last version that worked.
- Arguments go to the app in place of the made-up items, such as `-SomewhereLibraryPath <folder>`.

The build settings it needs are in the script, so other builds are unchanged.

### Signing

- **Debug** builds are ad-hoc signed, so they build and run without an Apple developer account. macOS sees every ad-hoc rebuild as a new app, so permissions such as Screen Recording and Automation stop applying after a rebuild. To keep them, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` (it's git-ignored), set a signing identity from your keychain (and your team, if it differs) and run `xcodegen generate`.
- **Release** builds are signed with a Developer ID Application certificate for direct distribution, with the hardened runtime on.

The bundle ID is `com.rcurio.Nen`. The team and signing settings live in `project.yml`.

### Requirements at runtime

Somewhere runs on macOS 14 and later. On-device AI needs macOS 26 or later on Apple Silicon and is checked at runtime (`OnDeviceAI.status`); on other Macs titles, tags and summaries need the user's own key or Ollama.

### First steps

A new library opens on three steps: ⌥⌘S to try, ⌥⌘4 to try, and a choice of starting with a Space of example saves or an empty library. Saving something goes on to the next step, and any step can be skipped. macOS asks for Screen Recording when the screenshot is tried, and if it reopens Somewhere the steps carry on where they were. A library with anything in it never shows them. The code is in `Somewhere/Welcome/`.

To see them again without touching your library, run a debug build with `-SomewhereFixtureItems 0 -WelcomeStep save`.

### Text in screenshots

While the library window is open, Somewhere reads the words in saved pictures, screenshots, GIFs (first frame) and posts' photos, newest first, and adds them to search. It uses Apple's Vision on the Mac, so it works on every Mac Somewhere runs on and nothing leaves it. It can be turned off in Settings, under AI. The code is in `Somewhere/Library/Text/`.

### Search by meaning and similar saves

Describe a save roughly and search finds it: "old travel poster with a big ship", or "essay about why good taste can be learned". Saves with the words you type come first, then those about the same thing. A word that is only in a few saved articles finds those too.

On Macs with Apple silicon this uses Google's EmbeddingGemma 2, which is inside the app and runs on the Mac. It reads pictures, and words in over a hundred languages. While the library window is open it goes through the library, newest first. Settings shows how far it is. It takes about a quarter of a second a save on an M5 Max, and several hundred MB of memory while it works, which it gives back after two idle minutes. It always finds the nearest saves it can, so a search for something you never saved can show a few that have little to do with it.

Links are found by what their page says, and PDFs by their text. A page is read when the link is saved, as anyone not signed in would see it, and its words are kept beside the save. **Links from before are read too**, once, while the window is open. Pages that are drawn by scripts or need signing in only have their title and description.

Intel Macs, and saves the model hasn't read yet, use the English word embedding in macOS and the labels Apple's Vision gives pictures. Similar, beside a selected save, uses those on every Mac. In Low Power Mode, or while the Mac is hot, this and the other background work does new saves and leaves those older than an hour for later. Each has its switch in Settings, under AI. The code is in `Somewhere/Library/Meaning/`.

### The AI that writes

Titles, tags and summaries need a language model. On a Mac that has Apple Intelligence that is Apple's, from the start and without anything leaving the Mac. If it is turned off or still downloading, Settings says so, and it starts by itself once it is ready. In Settings, under AI, the user can choose another: Anthropic, Gemini, Mistral, OpenAI or OpenRouter with their own key, Ollama on the same Mac without one, or none. Nothing is sent anywhere until they do. A key is only kept once it works, and only in the Keychain. A model is only used once it has answered. When the service can't be reached, turns the key down or is out of credit, Settings says so and Somewhere waits five minutes before it asks again. A save that only the service won't take is tagged from its picture instead, so it doesn't hold up the others.

Each new save without a title or tags gets some while the library window is open. Only saves made after a model was chosen are sent, never the library from before, and only their words: the title, note and text, the address of the page without what comes after a `?`, the words in the picture and Vision's labels for it, at most 2,000 characters. Pictures and files stay on the Mac. Each save is done once, and a title or tags you wrote are never changed. Links keep their page's title, posts their author's name, and quotes and short notes go without one. It can be turned off with Write titles and tags. The code is in `Somewhere/AI/`.

### Summaries

Links, PDFs, posts, and quotes and notes of 300 characters or more get a summary of a sentence or two, shown beside the selected save. For a link, Somewhere reads the page again, as anyone not signed in would see it. At most 3,000 characters are sent, from the start of the text. With Ollama, saves from before get one too, newest first, as nothing leaves the Mac and it costs nothing. So they do with Apple's model, except links, whose pages it would have to read without anyone asking. With a key, only new saves do, and an older one gets it with Write summary in the inspector. Apple's model isn't asked about a text in a language it can't read, such as Tagalog. A summary can be edited, and one that is cleared isn't written again unless you ask. Search finds its words. It can be turned off with Write summaries. The code is in `Somewhere/AI/Summaries.swift`.

### Suggested Spaces

In Unsorted, a selected save, or one under the pointer, shows the Space it could go in. Press A or click it to file the save there. With several selected, A files each in its own. The suggestion comes from what is already filed: the six saves most like this one by subject, look, tags and site vote for the Spaces they are in, and a Space's name counts too, so a new one can be suggested. When no Space is clearly ahead there is no suggestion, and A shakes the card. It uses the same numbers as search by meaning, runs on the Mac and can be turned off in Settings, under AI. Suggestions are worked out while the window is open and not saved in the library. The code is in `Somewhere/Library/Organise/SpaceSuggestions.swift`.

### Automatic sorting

Off by default. Turn on Sort automatically in Settings, under AI, and new saves go into their suggested Space by themselves when it is almost certain. It asks for more than a suggestion does: on a real library it filed about a third of the saves, all where they belonged. The rest stay in Unsorted with their suggestion. It never makes a Space, never touches what was saved before it was turned on and leaves alone what you have selected or open. A new save it isn't sure of can still follow later, once you have filed more like it or its picture has been read.

What AI filed has sparkles beside its Space, and the Sorted by AI status filter lists it. Take it out of the Space, or choose Put back in Unsorted from its menu, and it returns to Unsorted and isn't filed or suggested there again. Suggestions learn from what you filed, never from what AI did. It works while the window is open. The code is in `Somewhere/Library/Organise/AutomaticSorting.swift`.

### MCP server

Somewhere can let AI apps search the library through a read-only [MCP](https://modelcontextprotocol.io) server with two tools, `find` and `read`. It is off until it is turned on in Settings, under AI, which also has a prompt that asks an AI app to set up the connection and the configuration to paste by hand. The AI app starts it as `Somewhere.app/Contents/MacOS/Somewhere mcp` and talks to it over stdin and stdout. The code is in `Somewhere/MCP/`; `LibraryReader` is the only way it reaches the library and has no way to write to it.

Debug builds accept `-SomewhereLibraryPath <folder>` after `mcp`, as the app does.

### One shortcut to save anything

Press ⌥⌘S in any app. Selected text is saved as a quote. With none selected, a browser's page is saved as a link, and anywhere else the capture panel opens. The first time, macOS asks for the permission that reading selected text needs. Without it, Somewhere still saves pages and opens the panel. ⌥⌘4 takes a screenshot.

Each of the three can also have a shortcut of its own in Settings, under General. They have none to begin with. The code is in `Somewhere/Capture/SaveAnything.swift`.

### Capture panel

Press ⌥⌘S in any app but a browser with nothing selected, or choose **New capture** in the menu bar. Type a note and press Return. Shift-Return starts a new line and Esc closes the panel. Pasted words and addresses go in the field first. A pasted picture, and any file, picture or link dropped on the panel, is saved at once, with what you typed as its note. The app you were in, or the one you dragged from, is kept as the source unless you take it off. The code is in `Somewhere/Capture/CapturePanel.swift`.

### Save the page in your browser

Press ⌥⌘S in Safari, Chrome, Arc, Brave, Edge, Vivaldi or Chromium with nothing selected to save the page in front as a link in Unsorted. Somewhere then reads the page itself for its picture, icon and details. A page that is already in the library isn't saved twice.

The first time you use it with each browser, macOS asks whether Somewhere may control it. Somewhere only reads the front tab's address and title. If you refused, turn the browser on for Somewhere in **System Settings → Privacy & Security → Automation**. The code is in `Somewhere/Capture/Page/`; to support another browser, add its bundle ID and the codes from its scripting dictionary to `BrowserTerms`.

### Save selected text

Select text in any app and press ⌥⌘S to save it as a quote in Unsorted, with the app it came from and, in the browsers above, the page. Or choose **Services → Save Quote to Somewhere** in the app's own menu or by right-clicking the text, which works in most Mac apps and needs no permission.

The first time you press the shortcut, macOS asks you to turn Somewhere on in **System Settings → Privacy & Security → Accessibility**, called **Device Control and Data Access** from macOS 27. Somewhere asks the app in front for its selected text. When the app doesn't say, as in many browsers and PDFs, it presses ⌘C for you and puts back what was on the clipboard. The code is in `Somewhere/Capture/Quote/`.

### Chrome extension

`extension/` is plain JavaScript with nothing to build. To try it:

1. Build and open Somewhere once. At every launch it tells Chrome where it is, in `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.rcurio.nen.json`. The last copy of Somewhere opened is the one Chrome uses.
2. In Chrome, open `chrome://extensions`, turn on Developer mode, choose **Load unpacked** and pick the `extension` folder.
3. Click the Somewhere button or press ⌘⇧S to save the page, or what is selected on it. Right-click an image, video, link or selected words and choose **Save to Somewhere** to save just that. A selected hex code, such as `#A4502B`, is saved as a colour. Posts on X, Reddit, Bluesky and Hacker News, and open posts on Instagram, Threads and LinkedIn, are saved with their author, words, date and photos or video. A post that can't be read is saved as a link. Right-click the Somewhere button to screenshot an area, what's on screen or the whole page, to choose from every image on the page, or to pick a colour off it.

A page is saved as a link with its picture: the video's from YouTube, Vimeo, TikTok and Loom, else the one it shares, else a screenshot of what is on screen. A link to a page that isn't open is read by Somewhere itself. Videos are saved whole, whatever their size, unless the site streams them in pieces, when the page is saved instead. Pages Chrome keeps extensions out of, like PDFs and the Chrome Web Store, show how the save went on the Somewhere button.

To keep a YouTube video for offline playback, right-click a YouTube video page or a link to a video and choose **Save YouTube video to Somewhere**. The first time, install the local download tools with `brew install yt-dlp ffmpeg deno`. Somewhere saves a finished MP4 with the YouTube source URL in Unsorted. This action takes one video at a time. The regular **Save to Somewhere** action saves a bookmark.

Chrome starts Somewhere itself for each save (native messaging), so Somewhere doesn't have to be open and there is no server. The code is in `Somewhere/Browser/`; `BrowserSession` lists the messages. Only the extension whose id is in `BrowserConnection` can connect. The id follows from `key` in `extension/manifest.json`, so when the Chrome Web Store gives the published extension its own key, update both.

## Repo layout

- [Somewhere](Somewhere/) contains the Mac app and [SomewhereTests](SomewhereTests/) contains its tests.
- [Chrome extension](extension/) runs directly from source.
- [Project definition](project.yml) generates the Xcode project and scheme.
- [Product spec](spec/Somewhere%20v1%20spec.md) covers Mac v1, the desktop roadmap and planned pricing. The [issues](../../issues) track progress.
- [Design rules](design/design-rules.md), [brand assets](design/logo/) and [mascot explorations](design/mascots/) document the visual identity. Read [Motion and feedback](design/design-rules.md#motion-and-feedback) before adding a control or a screen: it lists how each kind of action answers and which animation to use.
- [Reports](reports/) and [naming research](research_notes/) retain the names used when they were written.

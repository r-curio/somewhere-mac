# Somewhere design rules

The interface should explain itself. If a screen needs a caption to be understood, fix the screen, not the caption.

Tokens live in the Paper files "Nen · Midnight" and "Nen · Design exploration"; where they differ, "Nen · Midnight" wins. Use them for every value. Don't type raw hex codes or pixel sizes.

## Somewhere and Wisp

Use **Somewhere** for the product and **Save to Somewhere** for the action. [Wisp](logo/README.md) holds a vermilion bookmark with a V-shaped notch. Use the full-colour artwork for the app icon and the template silhouette in the menu bar.

On a new save, Wisp dips, blinks and lifts the bookmark once. A burst of saves shares a gesture. In Chrome the ink ring turns while saving, then gives way to Wisp on success. Skip the celebration for duplicates, errors and Reduce Motion. The [motion reference](mascots/somewhere-loading.mp4) enlarges the icon above the real card for clarity.

## Agreed rules

1. **No separator characters.** No `·`, `•`, `|`, `/` or `—` joining bits of text, as in "Inbox · 12 waiting" or "Quote · Safari". If two pieces of information belong together, use layout: put them on separate lines, in separate columns, or apart with spacing.
2. **No eyebrows.** No small label above a heading or section that announces what follows ("INBOX", "CURATOR'S NOTE", "NEW"). The heading or the content says it. The one exception is "Spaces" in the library sidebar, which separates your Spaces from the built-in places. While the sidebar is folded to icons, a short line does that job.
3. **No explanatory subtext.** No helper lines under titles, buttons, cards or settings that describe what the thing does. If a control needs explaining, rename it, change its icon or redesign it. The one exception is Settings, where each row has a grey line saying what it does.
4. **Show only metadata that changes what you do next.** A quote card doesn't need to say "Quote". A screenshot card doesn't need to say "Screenshot". Show the source or date only where it helps you find or act on the item, such as in the detail view.

12. **No full stops on interface text.** Headlines, empty states, buttons, labels and titles end without a ".", as in "All sorted" or "Nothing here yet". Saved content (quotes, notes, recognised text) keeps its own punctuation. Question marks stay where the text really asks something.

14. **No trailing dots on labels.** Menu items, buttons, placeholders, progress text and every other label end without "…" or "...", even when they open a window or ask a question first: "Settings", "Choose Icon", "Delete". This departs from the macOS convention on purpose. An ellipsis stays only where saved content has been cut short, as in search excerpts and long titles.

15. **No beige.** No beige, cream or warm paper in the interface. Quiet fills, such as the note box and hovered controls, are a cool light grey (`#F3F5F8`), and everything else sits on white. Saved content keeps its own colours, beige included.

16. **Every action answers, where it happened.** "Copy" turns into a tick and "Copied" for a moment, a star fills, a count rolls to its new number, a card says "Added to Favorites" in its middle. What can't be done shakes. The control keeps its width while it answers, so nothing beside it moves. Say nothing extra when the change already shows, such as a card leaving the grid. Never a toast in a corner of the window. See [How actions answer](#how-actions-answer).
17. **Nothing jumps.** What appears, leaves or makes room for something else moves there, in under a third of a second, and leaves a little faster than it came. Things grow from almost their own size, never from nothing, and only what is done (a star, a tick) bounces. Typing and arrow keys never wait for motion. With Reduce Motion things fade and don't move. Views use the shared animations and never make up their own times. See [Which animation to use](#which-animation-to-use).

## Proposed rules (follow these unless the user says otherwise)

5. **No all-caps tracked labels.** Use sentence case everywhere. Label text uses normal tracking.
6. **One accent, one job.** `--color-accent` (vermilion) belongs to the bookmark in Wisp’s artwork and appears nowhere else in the interface. Errors and delete warnings never use it: they use words and the standard macOS alerts. `--color-marker` (highlighter yellow) is likewise kept for one job: the band behind each line of a saved highlight.
7. **One font, Instrument Sans.** Headlines, view titles and quotes use the medium weight, and the biggest headlines are set slightly tight. Reading text and controls use regular, with medium or semibold for emphasis. Display sizes are only for big moments: headlines, empty states and onboarding. Don't add a second family.
8. **Grey second line only on display headlines.** `--color-text-subtle` is for the second line of a big headline. Small text uses `--color-text` or `--color-text-muted`, so it stays readable.
9. **Content first.** Saved items carry the colour and personality. The interface around them stays quiet: a light sheet, cool grey fills, hairline borders, no shadows (the round buttons floating over the info sheet have a faint one, because they have no bar of their own). The window wears one theme colour (Midnight, Denim, Lagoon, Graphite or Blush) and the content sits on `--color-sheet`, set 8px into it, the same in every theme. `--color-surface` is note cards, note boxes and hovered controls. Indigo (`--color-brand`) marks only view titles, icons on the sheet, focus and selection, in every theme. Solid fills (the one primary action, switches that are on) take the theme's colour. Reading text stays `--color-text`. The one exception: windows that float over other apps (the quick-note panel, the Screen Recording panel) keep the standard macOS window shadow, so they read as above the app beneath. They get no border. Save confirmations and errors use macOS notifications, never a custom toast. The exception is Chrome, where the extension's save card confirms the save on the page itself, floats with a shadow, and takes a tag or a note.
10. **Prefer fewer elements.** When choosing between adding something and removing something, remove it.
11. **One shape per job.** Anything you can click (buttons, search, sidebar rows, tag chips, pickers, icon buttons) uses `--radius-sm`. Containers (cards, sheets, the selection bar, saved images, text boxes, app icons) use `--radius-md`. The library sheet set into the window uses `--radius-lg`. Only status marks (selection checks, the AI badge) and the buttons floating at the bottom of the info sheet are fully round. Controls come in two heights: regular (36px: `--spacing-2` × `--spacing-4` padding, `--text-sm`) and small (28px: `--spacing-1` × `--spacing-3`). Buttons have a 1px `--color-border-strong` outline, tags are white with the same outline and a small grey # before the name (a folder for a Space), with the remove cross showing on hover (in the info sheet it always shows, and a plus after the last one adds more), and a theme-coloured fill is kept for the one primary action on screen. The selection bar is frosted white with icons only; the one under the pointer grows to show its name.
13. **Haunted in the sidebar, MingCute everywhere else.** Sidebar places, Spaces and the pages of Settings use our own filled Haunted set: soft, solid things, most with one piece (a lid, a flap, a lens) hovering a little free of the rest. No eyes, smiles or marks that read as a face, because Wisp is the only one with those. Change or add one in `design/sidebar-icons/draw.js`, never by editing the SVG, and check that it reads at 20px before using it. Every other icon in our own windows, such as buttons and toolbars, comes from the outline version of [MingCute](https://github.com/mingcute-design/mingcute-icons) (`add-line`, `sidebar-left-line`, Apache 2.0), or its solid version for a button that is on (`star-fill`) and marks on a card. Don't mix in a third set. A Space can have its own icon and colour, with a folder as the default. Never red, which means unsorted.

## Motion and feedback

How to follow rules 16 and 17. Look here before adding a control or a screen. If nothing fits, add it here and to the shared code rather than making something up in one view.

### How actions answer

| What happened | How it answers | In code |
|---|---|---|
| A control is pressed or hovered | It gives a little, and its fill fades in | `answersPointer`, `.somewherePress`, `.somewhereIconPress` |
| A button copied something | Its words become a tick and "Copied" for 1.6 seconds, at the same width | `SomewhereCopyButton` |
| A round button copied something | Its icon becomes a tick, with "Copied" above it, kept inside the sheet | `SomewhereFloatingButton(done:)` with `Confirmation` |
| A menu did something to a save | What was right-clicked says it in its middle, the card or the picture in the info sheet: "Added to Favorites", "Copied" | `ItemMenu(notes:)`, `CardNotes.show` |
| Something is turned on or off | Its icon becomes the other one with a small bounce | `SomewhereSwappingIcon` |
| Typed words were kept | A tick beside the field | `Confirmation` |
| A number changed | Its digits roll | `.contentTransition(.numericText(value:))` |
| It can't be done | It shakes | `.shakes(with:)` |
| It takes a while | The button says so and can't be pressed again, for at least half a second | `SomewhereSwappingLabel`, `SomewhereMotion.shortestWait` |

- Say it only once it's true. A copy that failed never says "Copied".
- Use a few words in the past tense: "Copied", "Saved", "Added to Recipes".
- Tell VoiceOver too. `Confirmation` and `cardNotes` already do.
- Saves made from another app are confirmed by a macOS notification and Wisp, as in rule 9. Errors that need a decision use the standard macOS alert.

### Which animation to use

| What changes | Use | Time |
|---|---|---|
| A fill or outline under the pointer | `.somewherePress` | 0.1 s |
| One icon becomes another | `SomewhereSwappingIcon`, or `.somewhereSwap` | 0.32 s in, 0.16 s out |
| A card, tag or row joins or leaves, or a sheet opens | `.somewhereGrow(from:)`, from where it was clicked | 0.24 s in, 0.16 s out |
| A bar or panel comes from an edge | `.somewhereRise(from:)` | 0.24 s in, 0.16 s out |
| Something is laid over the window or the grid | `.somewhereFade` | 0.24 s in, 0.16 s out |
| All of a place, page or save is replaced | `.fadesIn(with:)` | 0.2 s |
| Things make room for each other | `.animatesLayout(with:)` | 0.32 s |

- The selection bar's growing buttons have a curve of their own, in `SelectionBarMetrics`, with the shared times.
- What was clicked stays under the pointer. When the info sheet opens, the grid makes room around the clicked card.
- A change halfway through another carries on from where things are. It never waits for the first to end or starts over.
- The times are in `SomewhereMotion` in [Tokens.swift](../Somewhere/Design/Tokens.swift) and the animations in [Motion.swift](../Somewhere/Design/Motion.swift). The extension repeats the times at the top of [card.js](../extension/card.js) and [tools.js](../extension/tools.js), so change them together. [MotionTests.swift](../SomewhereTests/MotionTests.swift) fails if one goes over a third of a second.

### What stays instant

- Typing, arrow keys and scrolling
- The capture panel growing as you type
- The overlay for choosing part of the screen, which goes at once so it's never in the picture

Only illustrations and the moment of saving may take longer than a third of a second: Wisp's gesture, the save card in Chrome, the welcome steps and the empty library.

### Before it counts as done

- Turn on Reduce Motion. Things fade or are simply there, nothing slides, grows, bounces or shakes, and every answer still shows.
- Do it twice quickly, and undo it halfway.
- Try it in a library of thousands of saves. If the grid stutters, use a simpler animation.
- Watch what is beside it. Nothing else should shift.

## Somewhere and Wisp

Wisp is the indigo ghost who marks the spot with a vermilion bookmark. The full-colour mark appears in the Dock, the About header, the first-save illustration and Chrome. The menu bar uses a single-colour silhouette. The sidebar has no Wisp.

Use **Save to Somewhere** for the Chrome action and **Saved to Somewhere** for confirmation. Keep the display name in title case. See the [logo assets](logo/) for the light and dark variants.

After a successful save, Wisp blinks, hops and raises the bookmark once. On Mac the menu bar icon makes the gesture, even when notification banners are off. Chrome plays the gesture on the save card with a small glint. A batch gets one gesture. Keep Wisp still for duplicates, errors and Reduce Motion.

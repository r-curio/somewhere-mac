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

## Proposed rules (follow these unless the user says otherwise)

5. **No all-caps tracked labels.** Use sentence case everywhere. Label text uses normal tracking.
6. **One accent, one job.** `--color-accent` (vermilion) belongs to the bookmark in Wisp’s artwork and appears nowhere else in the interface. Errors and delete warnings never use it: they use words and the standard macOS alerts. `--color-marker` (highlighter yellow) is likewise kept for one job: the band behind each line of a saved highlight.
7. **One font, Instrument Sans.** Headlines, view titles and quotes use the medium weight, and the biggest headlines are set slightly tight. Reading text and controls use regular, with medium or semibold for emphasis. Display sizes are only for big moments: headlines, empty states and onboarding. Don't add a second family.
8. **Grey second line only on display headlines.** `--color-text-subtle` is for the second line of a big headline. Small text uses `--color-text` or `--color-text-muted`, so it stays readable.
9. **Content first.** Saved items carry the colour and personality. The interface around them stays quiet: a light sheet, cool grey fills, hairline borders, no shadows (the round buttons floating over the info sheet have a faint one, because they have no bar of their own). The window wears one theme colour (Midnight, Denim, Lagoon, Graphite or Blush) and the content sits on `--color-sheet`, set 8px into it, the same in every theme. `--color-surface` is note cards, note boxes and hovered controls. Indigo (`--color-brand`) marks only view titles, icons on the sheet, focus and selection, in every theme. Solid fills (the one primary action, switches that are on) take the theme's colour. Reading text stays `--color-text`. The one exception: windows that float over other apps (the quick-note panel, the Screen Recording panel) keep the standard macOS window shadow, so they read as above the app beneath. They get no border. Save confirmations and errors use macOS notifications, never a custom toast. The exception is Chrome, where the extension's save card confirms the save on the page itself, floats with a shadow, and takes a tag or a note.
10. **Prefer fewer elements.** When choosing between adding something and removing something, remove it.
11. **One shape per job.** Anything you can click (buttons, search, sidebar rows, tag chips, pickers, icon buttons) uses `--radius-sm`. Containers (cards, sheets, the selection bar, saved images, text boxes, app icons) use `--radius-md`. The library sheet set into the window uses `--radius-lg`. Only status marks (selection checks, the AI badge) and the buttons floating at the bottom of the info sheet are fully round. Controls come in two heights: regular (36px: `--spacing-2` × `--spacing-4` padding, `--text-sm`) and small (28px: `--spacing-1` × `--spacing-3`). Buttons have a 1px `--color-border-strong` outline, tags are white with the same outline and a small grey # before the name (a folder for a Space), with the remove cross showing on hover, and a theme-coloured fill is kept for the one primary action on screen. The selection bar is frosted white with icons only; the one under the pointer grows to show its name.
13. **Haunted in the sidebar, MingCute everywhere else.** Sidebar places, Spaces and the pages of Settings use our own filled Haunted set: soft, solid things, most with one piece (a lid, a flap, a lens) hovering a little free of the rest. No eyes, smiles or marks that read as a face, because Wisp is the only one with those. Change or add one in `design/sidebar-icons/draw.js`, never by editing the SVG, and check that it reads at 20px before using it. Every other icon in our own windows, such as buttons and toolbars, comes from the outline version of [MingCute](https://github.com/mingcute-design/mingcute-icons) (`add-line`, `sidebar-left-line`, Apache 2.0), or its solid version for a button that is on (`star-fill`) and marks on a card. Don't mix in a third set. A Space can have its own icon and colour, with a folder as the default. Never red, which means unsorted.

## Somewhere and Wisp

Wisp is the indigo ghost who marks the spot with a vermilion bookmark. The full-colour mark appears in the Dock, the About header, the first-save illustration and Chrome. The menu bar uses a single-colour silhouette. The sidebar has no Wisp.

Use **Save to Somewhere** for the Chrome action and **Saved to Somewhere** for confirmation. Keep the display name in title case. See the [logo assets](logo/) for the light and dark variants.

After a successful save, Wisp blinks, hops and raises the bookmark once. On Mac the menu bar icon makes the gesture, even when notification banners are off. Chrome plays the gesture on the save card with a small glint. A batch gets one gesture. Keep Wisp still for duplicates, errors and Reduce Motion.

# Library format on disk

Somewhere keeps saves and Spaces in one local folder of plain files. The Mac app
defines the format the [future Windows port](../spec/Somewhere%20v1%20spec.md#windows-port)
will use. Mac v1 has no automatic device sync. Copy the entire library folder for
a backup, including the original media and JSON files.

The code lives in `Somewhere/Library/`: `Item.swift` (the models), `Sidecar.swift` (the
on-disk wrapper and migrations), `LibraryStore.swift` (create, read, update and
delete) and `Thumbnailer.swift`.

## Where the library lives

`LibraryStore` takes the library root as a URL. For now the app uses
`~/Library/Application Support/Nen/Library` (`LibraryStore.defaultRootURL()`).
The folder still uses the original name so upgrades open the same library and reuse
its search index. Leave it in place. The name on disk is independent of the name in the Dock.

## Desktop compatibility

Both desktop apps will use the same layout below the library root. The root path,
search index, settings, shortcuts and collapsed Spaces belong to each device.
Keep the file format independent of the future optional sync service.

When the Windows port begins, test with a **copy** of a sample library. Use a
separate folder for each app and close the writer before copying the files.

1. On Mac, save a quote with a source, a post with several photos and a tagged
   image. Put the image in a nested Space and move the quote to Trash.
2. Open a copy on Windows without the Mac index. Check IDs, dates, source URLs,
   attachment order, Space counts, search results and Trash contents.
3. On Windows, restore the quote, edit the image note and add a new item.
   Reopen a copy on Mac. Check those changes and verify the original media
   and untouched metadata survived. Repeat starting on Windows.
4. On both platforms, test older, newer and incomplete files against the
   [migration rules](#migrations) and [Mac storage tests](../SomewhereTests/LibraryStoreTests.swift).
   Opening a newer schema must leave its files intact.

## Folder layout

```
Library/
├── Items/
│   ├── 6F1C2B0E-4A7D-4E55-9C1A-2D3B4E5F6A7B/
│   │   ├── original.png      the saved file, written once
│   │   ├── thumbnail.jpg     made from the original
│   │   ├── extra-1.jpg       a post's second photo, then extra-2 and so on
│   │   ├── icon.png          a link's site icon, when it has no picture
│   │   ├── words.txt         what a link's page or a PDF says, for search
│   │   └── item.json         the sidecar
│   └── 0B9E…/
│       └── item.json         a note, quote or link can have no original
└── Spaces/
    ├── 3C4D….json            one file per Space
    └── 9A8B….json
```

- **One folder per item**, named by the item's UUID.
- **`original.<ext>`** is a copy of what was captured. The extension is kept and
  lower-cased. It is written once and never changed. That is when the item is
  created, except for a link saved without its page's picture: Somewhere reads the page
  afterwards and adds the picture then, if it has one. Notes, quotes and colours keep
  their words in the sidecar and have no original. A link may have none either.
- **`thumbnail.jpg`** is made for images (SVGs are drawn at thumbnail size), screenshots, GIFs (first frame) and videos
  (first frame), and PDFs (first page). Its longest side is at most 800 px. Transparent pixels are drawn
  onto white. If a thumbnail can't be made, the item is still saved without one.
- **`extra-<n>.<ext>`** are the files after the original, numbered from 1 in order, as for a post with
  several photos. They are listed in `extraFilenames`, written once with the item and never changed.
  Only the original has a thumbnail.
- **`icon.png`** is a link's site icon, at most 64 px, kept only when the link has
  no picture. It is written once, like the original.
- **`words.txt`** is the text of a link's page, or of a PDF, in UTF-8, one paragraph a line and at most 100,000
  characters. Search uses it, and it stays when the page is gone. It is written once. An empty one means there was
  nothing to read, so nobody tries again. It can be left out: an app that doesn't know it loses nothing but that.
- **`item.json`** holds everything else about the item. It is the only file in the
  folder that changes after creation.
- **`Spaces/<uuid>.json`** holds one Space's name, look, place in the sidebar and dates.

### How edits are stored

1. **Item edits change one small file.** Renaming, tagging, moving an item out of
   Unsorted or adding to a Space rewrites only that item's `item.json`. Renaming a
   Space rewrites only that Space's file. Moving a Space can also update its
   neighbours' positions or correct invalid parents.
2. **Space membership lives in the item**, in `spaceIDs`, not in a list inside the
   Space. Adding 50 items to a Space writes 50 separate sidecars and never touches
   the Space file.
3. **Deleting a Space removes only its file and those of the Spaces inside it.** Items keep the old id in `spaceIDs`,
   and readers ignore ids that have no Space file. Cleaning every member's sidecar
   would write many files at once and could drop valid memberships during an
   incomplete copy. Child Spaces' files go first and the parent's last. Deleting
   may also correct invalid parents in other Space files.
4. **The sidecar is written last.** A folder with no `item.json` is incomplete
   and is skipped. A sidecar or Space file that can't be read is left out, so one bad
   file never hides the whole library. Somewhere says how many were left out and shows
   them in Finder, and never changes or removes them.
5. **Writes are atomic** (write to a temporary file, then rename).
6. **Deleting an item only marks it.** `deletedAt` is set in its own `item.json`, and nothing
   else about it changes: the files, Spaces, tags and `inInbox` all stay. Putting it back clears
   `deletedAt`. An item with a `deletedAt` is in the Trash and left out of the other
   places and their counts, search, filters, and the MCP tools.
7. **Deleting for good moves the whole folder to the macOS Trash**, and only if the item is still
   marked as deleted on disk at that moment. Somewhere never erases the folder itself, and never empties
   its Trash on its own. A folder put back from the macOS Trash is in Somewhere's Trash again.

## Sidecar schema

Sidecars are UTF-8 JSON with sorted keys. Dates are ISO 8601 in UTC, to the second.
Every file has a top-level `schemaVersion`.

### `Items/<uuid>/item.json` (schema version 4)

```json
{
  "ai" : {
    "imageLabels" : ["poster", "orange"],
    "ocrText" : "SUMMER SALE",
    "processedAt" : "2025-12-06T05:48:20Z"
  },
  "createdAt" : "2025-12-06T05:46:40Z",
  "id" : "6F1C2B0E-4A7D-4E55-9C1A-2D3B4E5F6A7B",
  "inInbox" : true,
  "isFavorite" : false,
  "modifiedAt" : "2025-12-06T05:46:40Z",
  "note" : "For the summer cover",
  "originalFilename" : "original.png",
  "palette" : ["#F2A03D", "#1E1E1E"],
  "schemaVersion" : 4,
  "source" : {
    "appName" : "Safari",
    "bundleID" : "com.apple.Safari",
    "url" : "https://example.com/poster"
  },
  "spaceIDs" : [],
  "tags" : ["poster", "gradient"],
  "title" : "Warm gradient poster",
  "type" : "image"
}
```

| Field | Type | Notes |
| --- | --- | --- |
| `schemaVersion` | integer | Version of this file's shape. See Migrations. |
| `id` | UUID string | Same as the folder name. |
| `type` | string | One of `image`, `screenshot`, `gif`, `video`, `pdf`, `link`, `quote`, `note`, `colour`, `post`. |
| `title` | string | Written by AI when a picture, video, PDF or long note has none, editable by hand. Can be empty. |
| `text` | string, optional | The words of a quote or note. For a `colour`, its hex code, such as `#A4502B`, which is also its only palette colour. |
| `note` | string, optional | The user's own words about the item, on any type. Added in Chrome or in the detail view. |
| `summary` | string, optional | What a `link`, `pdf`, `post` or long `quote` or `note` says, in a sentence or two. Written by AI, editable by hand. Empty when there was too little to say or it was taken away, so it isn't written again. Missing means it hasn't been written. |
| `tags` | array of strings | Added by AI when there are none, editable by hand. |
| `spaceIDs` | array of UUID strings | The Spaces the item is in. Ids with no Space file are ignored. |
| `inInbox` | boolean | `true` until the item is sorted. The app shows these as "Unsorted". |
| `isFavorite` | boolean | `true` for items in Favorites. |
| `deletedAt` | date, optional | When the item was moved to the Trash, which lists the last deleted first. Missing means it isn't in the Trash. |
| `palette` | array of strings | Up to six main colours as `#RRGGBB`, the one covering the most area first. See Palettes. |
| `source.appName` | string, optional | App it was captured from. |
| `source.bundleID` | string, optional | That app's bundle id. |
| `source.url` | URL string, optional | Page or file it came from. For a `link`, the link itself. For a `quote` saved in Chrome, the page with a `#:~:text=` fragment that leads back to the words. |
| `details` | object, optional | For a `link` whose page says it is a product, book, film or recipe: `kind` (`product`, `book`, `film` or `recipe`), and whichever of `price` (ready to show, such as `£48`), `shop`, `author` (a film's director), `year`, `time` (a recipe's total time) and `yield` it states. Read from the page's JSON-LD or meta tags when the link is saved. |
| `post` | object, optional | For a `post`: `site` (such as `Bluesky`), and `handle` (such as `@jane.bsky.social`) and `postedAt` (ISO 8601) when known. The author's name is the item's `title` and the post's words its `text`. Its first photo or video is the original. |
| `extraFilenames` | array of strings, optional | Files after the original, in order: `extra-1.jpg` and so on. Absent when there are none. |
| `originalFilename` | string, optional | File name of the original in this folder. Set once, by the store. |
| `createdAt` | date | When it was saved. Never changes. |
| `modifiedAt` | date | When the sidecar was last saved. |
| `ai.imageLabels` | array of strings | What the picture shows, such as `beach`, for search. Up to eight, the surest first. |
| `ai.ocrText` | string, optional | Text found in the pictures of an `image`, `screenshot`, `gif` or `post`, for search. Empty when they were read and have none. Missing means they haven't been read yet. |
| `ai.sortedInto` | UUID string, optional | The Space AI filed it in by itself. While that is its only Space, it counts as filed by AI. Kept when it goes back to Unsorted, so AI doesn't try that Space again. |
| `ai.processedAt` | date, optional | When AI gave the save a title and tags, or found it needed none. Missing means it hasn't. It is done once, so a title or tags taken away don't come back. |

Version 1 files have no `isFavorite` and no `deletedAt`. They read as neither a favorite nor
deleted, and stay at version 1 on disk until the item is next edited. A version of Somewhere from before
version 2 skips files at version 2, so it doesn't show those items, and doesn't change them.

Version 2 files have no `note`. The version was raised so that an older version of Somewhere, which would drop the
note when rewriting a file, leaves files at version 3 alone. Version 3 files have no `summary`, and the version was
raised for the same reason.

Optional fields are left out when they have no value. Search embeddings are not stored here:
they belong to the search index, which can be rebuilt from the library.

#### Palettes

`palette` is read from the thumbnail when an item is saved, so it covers images, screenshots,
GIFs and videos. An empty palette means there is no picture, or its colours haven't been read yet.
While the library window is open, Somewhere fills in empty palettes in the background, for any type of
item that has a thumbnail or an original image. It never replaces a palette that is already there.
Finished palettes are written in batches, because every sidecar written makes the window reload.

The colours are in sRGB. Wide-gamut colours are brought into sRGB, and transparent pixels count as
white, as in the thumbnail. The order is the only record of how much of the picture each colour
covers, and colour search uses it to rank equally close matches. The code is in
`Somewhere/Library/Colour/`.

### `Spaces/<uuid>.json` (schema version 3)

```json
{
  "colour" : "orange",
  "createdAt" : "2025-12-06T05:46:40Z",
  "icon" : "palette-fill",
  "id" : "3C4D5E6F-1A2B-4C3D-8E9F-0A1B2C3D4E5F",
  "modifiedAt" : "2025-12-06T05:46:40Z",
  "name" : "Brand refresh",
  "parentID" : "9A8B7C6D-5E4F-4A3B-8C2D-1E0F9A8B7C6D",
  "position" : 1.5,
  "schemaVersion" : 3
}
```

| Field | Type | Notes |
| --- | --- | --- |
| `name` | string | |
| `position` | number, optional | Place among the Spaces at the same level, lowest first. |
| `parentID` | UUID string, optional | The Space this one is inside. Missing at the top level. |
| `icon` | string, optional | One of the saved names in `SpaceIcon`, such as `palette-fill`. They stay the same when the drawings change. Missing, or unknown to this version, draws a folder. |
| `colour` | string, optional | One of `orange`, `yellow`, `green`, `teal`, `blue`, `purple`, `pink`, `grey`. Each theme has its own shade. Missing, or unknown, draws the theme's plain icon colour. |

An icon or colour this version doesn't know is kept when the file is rewritten.

`position` is a fraction between the neighbours' positions, so moving one Space usually
rewrites only that Space's file. Version 1 files have no `position`; those Spaces are listed
last, by name, until a Space is next added or moved, which numbers them. Version 2 files have
no `parentID`, `icon` or `colour`, and show at the top level with a folder.

#### Spaces inside Spaces

Spaces nest one level deep. Each Space records its own parent. `SpaceTree` decides what is shown, and a
Space is never left out: it shows at the top level when the Space in its `parentID` is itself,
has no file, or is inside another Space. If A names B as its parent and B names A,
both show at the top level. Reading leaves the files alone. Moving a Space
or deleting one that holds others corrects the files.

A Space shows its own items and those of the Spaces inside it, each once. Its count, the Space
filter and the MCP `find` tool follow the same rule (`SpaceTree.including`). This is worked out
when reading: `spaceIDs` names only the Spaces an item was put in, never their parents. Which
Spaces are collapsed in the sidebar is a setting of each Mac and isn't in the library.

## Search index

`Somewhere/Library/Index/` keeps a SQLite index next to, not inside, the library:
`~/Library/Application Support/Nen/Index/<hash of the library's path>.sqlite`. It holds
full-text search over each item's title, tags, text, note, summary, source, OCR text, image labels and `words.txt`, the
pixel size of each original, and an embedding of what the item is about.

Three files beside it have the same name and an ending. `-looks.sqlite` holds how each picture looks, and
`-readings.sqlite` what the search model has read. `-items.sqlite` holds a copy of every `item.json`, because
opening thousands of small files takes about a second and each save from the browser starts a new process.

- **The item folders are the only source of truth.** The index is never synced and can be
  deleted at any time; it is rebuilt the next time the library is read.
- **It follows the files, not the app.** Each reload of the grid compares every sidecar's
  modification time (to the nanosecond) and size, and those of `words.txt`, with the index, and reads only those that
  are new or changed. An item is indexed exactly when the grid can show it: not before its
  `item.json` exists, and not while that file can't be read. Items in the Trash are indexed with
  a mark, so searching the library never finds them and searching the Trash finds only them.
- **Embeddings are made on each Mac.** What an item is about comes from its words, through the English
  word embedding in macOS, and is updated with the rest of the index. How a picture looks comes
  from Vision and takes longer, so it is filled in while the library window is open and kept for as long
  as the item is there, in its own file, so a new version of the index leaves it alone. Both are 32-bit numbers, about 4 KB an item: 57 MB for 10,000 items, where a
  search by meaning takes 20 ms. Embeddings from different models can't be compared, so
  a new revision of either starts its file again.
- **The search model adds its own**, on Macs with Apple silicon: 256 numbers for each picture, and for each part of
  about 1,300 characters of an item's words, at most 80 parts. An item is as close to a search as its closest part. They
  are made while the library window is open, and words again only when they change. About 1 KB a part. They are in their
  own file too, which a new `SearchModel.revision` starts again, as another model means other numbers.
- **There are no migrations.** `IndexDatabase.schemaVersion` is bumped when the tables or what
  goes in them change. A missing, damaged or differently versioned file is deleted and rebuilt. How pictures
  look and what the search model has read are taken over from an older index that still held it.
- **The copies are never trusted on their own.** One in `-items.sqlite` is used only while its sidecar has the
  same modification time and size, and otherwise the sidecar itself is read.
- **More than one process can use it.** It uses write-ahead logging, and an index refresh reads the
  folders while holding SQLite's write lock, so a second one waits and then finds little to do.

## Migrations

Item sidecars and Space files each have their own `SchemaMigrator` with a
`currentVersion` and a list of steps. When a file is read:

- **Same version:** decoded as is.
- **Older version:** each step runs in turn on the raw JSON (`steps[1]` turns
  version 1 into version 2, and so on), then it is decoded. Steps work on the JSON
  object, not on Swift types, so old steps keep working as the types change.
- **Newer version** (written by a newer Somewhere on another Mac): reading fails with
  `newerSchemaVersion`, so an older app never rewrites data it doesn't understand.
- **No version, or a missing step:** reading fails.

Reading never writes. A migrated file is saved at the new version the next time
the item or Space is edited, so opening the library on a new version of Somewhere
doesn't rewrite every file at once.

To change the schema: bump `currentVersion` in `SchemaMigrator.items` (or
`.spaces`), add a step keyed by the old version, update the Swift type, add a
test, and update this document.

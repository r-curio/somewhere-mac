# Somewhere filter studies

Open [the interactive comparison](filters.html) in a desktop browser. The prototype opens on **07 Split menu**. Drag in the color field, move the hue slider, or enter a three- or six-digit hex value. The thumbnails preview that shade. Click **Add color** or press Return to include it in the results. Repeat for additional shades, or pick a preset circle to add a broader color family. The eyedropper is available in browsers that support screen color sampling.

To compare designs, switch to **01 Quick picks**. Select Blue, then hover over Green. The preview changes from 7 to 12 saves. Click Green to keep the blue results and add the green ones. Select the Outdoors Space to narrow those results. Search still works on top of the filters.

**Try example** loads eight values. The five matching saves are At the waterline, Blue hour, Pistachio, Along the trail and Winter sky.

| Group | Either value matches |
| --- | --- |
| Color | Blue or Green |
| Spaces | Outdoors or Art direction |
| Type | Images or Colors |
| Tags | nature or identity |

Each save must match all four rows. A save that matches multiple values appears once. An empty group imposes no condition. The numbers beside options count saves with that value under the other groups and search. The hover preview shows the actual result total after a click, accounting for overlapping matches. When nothing matches, the empty state offers to clear the group that would bring back the most saves.

## What to compare

Select a number, use the arrow keys, or press 1 through 9 and 0. F shows or hides the filters. Escape closes the active menu. Try the same selection across the ten designs, then click a save to see how much room remains alongside Info.

| Variant | Best use | Trade-off |
| --- | --- | --- |
| 01 Quick picks | Choosing colors immediately and adding criteria from three menus | Named colors rely on hover or accessible labels |
| 02 Filter shelf | Comparing choices across groups at once | More vertical space above the grid |
| 03 Navigator | Keeping the grid tall during a long search | Filters temporarily occupy the navigation sidebar |
| 04 Command menu | Typing a known tag, Space, color or type and pressing Return | Covers part of the results while open |
| 05 Visual index | Recognizing a Space by its contents | One example image can only suggest the collection |
| 06 Rule builder | Reviewing how several conditions combine | More controls to scan for a simple search |
| 07 Split menu | Browsing long lists without closing the menu | Requires choosing a category first |
| 08 Color studio | Seeing the relative frequency of colors | A save can contribute to several bands |
| 09 Floating dock | Keeping options near the bottom of the window | Overlaps the lower rows while open |
| 10 Saved mixes | Reusing a combination during a project | Custom mixes last for this demo session |

**Selected direction** is 07 Split menu. The filter count includes each custom shade. Custom shades and named colors combine in the same Color group. Removing an individual chip keeps the other filters in place.

## Research behind the choices

- [Baymard on combining filter options](https://baymard.com/research-articles/allow-applying-of-multiple-filter-values) informed the OR rule inside each group and the AND rule across groups.
- [Algolia on faceting](https://www.algolia.com/doc/guides/managing-results/refine-results/faceting) informed the contextual counts. The forecast adds a second number to show what a click will actually do.
- [Eagle’s search workflows](https://en.eagle.cool/blog/post/how-to-search-for-files-in-eagle) inspired direct color selection, tag matching and reusable combinations.
- [Linear’s filtering patterns](https://linear.app/docs/filters) inspired the searchable menu and readable rule rows.
- [Mobbin’s search updates](https://mobbin.com/changelog) informed the choice to retain the current search and filters across variants.

## Scope and checks

This self-contained Mac design prototype uses 32 sample saves. Photo colors were grouped into twelve families from 64 by 64 pixel samples. Graphic and text cards have assigned colors. Custom shades use the native app’s palette extractor on the embedded photos and the same perceptual distance threshold as Somewhere’s color search. A color needs to be close to a palette entry to match. A single pixel in a photo may not appear in its palette. Sample tags were supplemented to demonstrate overlapping results. All edits and custom mixes reset on reload. The prototype does not read or write the native library.

Browser checks exercised two simultaneous selections in each group in all ten variants at 1440 px with Info closed and 1080 px with Info open. Both runs returned the same five saves. They also covered saved mixes, keyboard selection, search, editing tags, and recovery from zero matches. The lowest measured contrast among the sampled default interface text pairs was 5.42 to 1. This excludes artwork and color swatches.

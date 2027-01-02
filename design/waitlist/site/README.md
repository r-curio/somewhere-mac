# Somewhere waitlist page

Plain HTML, CSS and JavaScript with nothing to build. Upload this folder to any static host. Nothing loads from other sites.

To look at it here, run `node ../serve.mjs` and open http://localhost:4321. Opening the file directly shows a still picture in place of the wall, because browsers block it.

## Before launch

1. Set `WAITLIST_URL` at the top of `site.js`. It gets a POST of `{"email": "…"}` as JSON and should answer with a 2xx status. Until then the form only pretends, on localhost and in the Claude preview. On any other address it says the list isn’t open yet.
2. When the page moves to its own domain, change `og:url` and `og:image` in `index.html` to match, or shared links will show the old address.
3. Check the picture rights in [CREDITS.md](../CREDITS.md), above all the three posters and the Seneca translation.

## Where it runs

Railway, project `somewhere-waitlist`, service `site`, at https://somewhere-waitlist.up.railway.app. Merging doesn't update it. To put up a new version, run `railway up` in this folder, after `railway link` the first time.

## Files

- `wall.js` is the 3D wall and its search box. The searches it types by itself are in `TRY`.
- `site.js` is everything else. The library window is in `SPACES` and `PLACES`.
- `saves.js` lists the made-up library. The notes, quotes and articles are drawn from [cards.js](../cards/cards.js), the websites, code and newer recipes from [sites.html](../cards/sites.html) with `node sites.mjs`, at two sizes: `pics/` and `pics/2x/`.
- `wall.jpg` and `wall-phone.jpg` stand in when the browser can’t draw in 3D.
- `film/` holds the film, once wide and once for phones. It is drawn in HTML in [film](../film/film.js) and turned into video with `node render.mjs wide` and `node render.mjs tall`. Open `../film/film.html` through a local server to watch it live, where the space bar pauses and the arrow keys step.

three.js 0.170.0 (MIT), GSAP 3.12.5 (GSAP standard license) and Instrument Sans (SIL Open Font License) are included.

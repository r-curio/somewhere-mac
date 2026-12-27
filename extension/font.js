// Instrument Sans for the card and the tools. The page is handed the font's data rather than its
// address, because many sites block fonts from elsewhere. It has a name of its own, so a site that
// uses Instrument Sans keeps its own copy.

let data;

/** Without the font the card still shows, in the system's. */
export async function addFont(tabId) {
  try {
    data ??= await read();
    await chrome.scripting.executeScript({ target: { tabId }, func: install, args: [data] });
  } catch (error) {
    console.warn("Somewhere could not add its font", error);
  }
}

/** As base64, since only plain values can be passed to a page. */
async function read() {
  const response = await fetch(chrome.runtime.getURL("fonts/InstrumentSans.woff2"));
  const bytes = new Uint8Array(await response.arrayBuffer());
  let text = "";
  for (const byte of bytes) text += String.fromCharCode(byte);
  return btoa(text);
}

/** Runs in the page. */
function install(base64) {
  if (globalThis.somewhereFont) return;
  globalThis.somewhereFont = true;
  const bytes = Uint8Array.from(atob(base64), (character) => character.charCodeAt(0));
  document.fonts.add(new FontFace("Somewhere Sans", bytes, { weight: "400 500" }));
}

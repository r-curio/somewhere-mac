// Flips between the ten variants while choosing. Leave this file out of the one you ship.
(() => {
const V = [['01-wisp', 'Wisp'], ['02-wall', 'The wall'], ['03-drawer', 'The drawer'], ['04-color', 'The spectrum'], ['05-place', 'The place'], ['06-word', 'The word'], ['07-pile', 'The pile'], ['08-found', 'Lost and found'], ['09-desktop', 'The desktop'], ['10-lens', 'The lens']];
const at = V.findIndex(([d]) => location.pathname.includes('/' + d + '/') || document.documentElement.dataset.variant === d);
if (at >= 0 && !location.search.includes('bare')) {
  const go = i => `../${V[(i + 10) % 10][0]}/index.html`, el = document.createElement('nav');
  el.setAttribute('aria-label', 'Variants');
  el.innerHTML = `<style>.sw-bar{position:fixed;z-index:9999;right:20px;top:24px;display:flex;align-items:center;height:36px;border-radius:18px;background:rgb(20 22 28/.82);backdrop-filter:blur(14px);-webkit-backdrop-filter:blur(14px);color:#fff;font:500 13px/1 "Instrument Sans",system-ui,sans-serif;box-shadow:0 0 0 1px rgb(255 255 255/.14);padding:0 4px}.sw-bar a{color:#fff;text-decoration:none;height:36px;min-width:32px;display:grid;place-items:center;border-radius:18px;padding:0 9px;opacity:.85}.sw-bar a:hover{opacity:1;background:rgb(255 255 255/.14)}.sw-bar svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}@media (max-width:820px){.sw-bar{top:20px;right:14px}}@media print{.sw-bar{display:none}}</style><div class="sw-bar"><a href="${go(at - 1)}" aria-label="Previous variant"><svg viewBox="0 0 16 16"><path d="M10 3L5 8l5 5"/></svg></a><a href="../index.html">${at + 1} of 10</a><a href="${go(at + 1)}" aria-label="Next variant"><svg viewBox="0 0 16 16"><path d="M6 3l5 5-5 5"/></svg></a></div>`;
  document.body.append(el);
}
})();

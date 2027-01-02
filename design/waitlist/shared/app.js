// <some-app title="All saves" pics="a,b,c" height="560"> draws the library window, as it looks on the visitor's own system.
// <some-os> is the switch between the two. It sets data-os on the page, which app.css follows.
const I = {
  all: 'M9.114 13.007c1.088.099 1.846.901 1.886 1.993v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838H5a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624v-4c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988v-3.988Zm14.108-1.999c1.088.099 1.846.901 1.886 1.993v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838h-4a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624v-4c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988v-3.988ZM9.114 3.007C10.202 3.106 10.96 3.908 11 5v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838H5a2.1 2.1 0 0 1-1.162-.376C3.307 10.244 3.024 9.645 3 9V5c.042-1.135.865-1.958 2-2h4ZM5.006 5.006v3.988h3.988V5.006Zm14.108-1.999C20.202 3.106 20.96 3.908 21 5v4a2.1 2.1 0 0 1-.376 1.162c-.38.531-.979.814-1.624.838h-4a2.1 2.1 0 0 1-1.162-.376c-.531-.38-.814-.979-.838-1.624V5c.042-1.135.865-1.958 2-2h4Zm-4.108 1.999v3.988h3.988V5.006Z',
  inbox: 'M22 18.04c-.067 1.67-1.29 2.893-2.96 2.96H4.96c-1.67-.067-2.893-1.29-2.96-2.96v-5.552c.016-.378.044-.614.174-.975l.2-.433L5.87 4.962c.38-.591.956-.925 1.657-.962h8.946c.554.029 1.064.241 1.439.661l.218.301l3.496 6.118c.235.456.352.896.374 1.408ZM8 13H4v4.96c.025.622.418 1.015 1.04 1.04h13.92c.622-.025 1.015-.418 1.04-1.04V13h-4v1.58c-.037.461-.226.861-.607 1.14c-.28.205-.482.253-.813.28H9.42c-.331-.027-.533-.075-.813-.28c-.381-.279-.57-.679-.607-1.14Zm2 1h4v-1.58l.064-.395c.2-.607.736-.975 1.356-1.025h3.857l-2.86-4.995H7.583L4.723 11H8.58c.62.05 1.156.418 1.356 1.025l.064.395Z',
  star: 'm12 19.093l-5.18 2.282l-.423.087l-.509-.117l-.411-.299l-.269-.448l-.048-.429l.57-5.632l-3.772-4.221l-.213-.375l-.046-.521l.157-.483l.344-.394l.393-.179l5.532-1.198l2.849-4.891l.291-.319l.481-.204h.508l.481.204l.291.319l2.849 4.891l5.533 1.198l.393.179l.343.394l.157.483l-.046.52l-.213.376l-3.772 4.221l.57 5.632l-.048.429l-.269.448l-.411.299l-.509.117l-.423-.087Zm7.621-9.069l-4.594-.995c-.356-.117-.44-.178-.661-.481L12 4.487L9.634 8.549c-.221.302-.305.363-.661.48l-4.594.995l3.132 3.505c.219.303.251.403.252.777l-.473 4.677l4.301-1.896c.357-.114.461-.114.818 0l4.301 1.896l-.473-4.677c.001-.374.033-.473.252-.777Z',
  tag: 'm16.258 10l-.5 4H19.5c.543.036 1 .428 1 1s-.457.964-1 1h-3.992l-.516 4.124c-.102.535-.549.939-1.116.868s-.9-.572-.868-1.116L13.492 16H9.508l-.516 4.124c-.102.535-.549.939-1.116.868s-.9-.572-.868-1.116L7.492 16H4.5c-.198-.013-.325-.033-.5-.134a1 1 0 0 1-.466-.607c-.176-.656.327-1.217.966-1.259h3.242l.5-4H5c-.198-.013-.325-.033-.5-.134a1 1 0 0 1-.466-.607C3.858 8.603 4.361 8.042 5 8h3.492l.516-4.124c.102-.535.549-.939 1.116-.868s.9.572.868 1.116L10.508 8h3.984l.516-4.124c.102-.535.549-.939 1.116-.868s.9.572.868 1.116L16.508 8H20c.198.013.325.033.5.134c.228.132.398.353.466.607c.176.656-.327 1.217-.966 1.259Zm-6 0l-.5 4h3.984l.5-4Z',
  find: 'm15.605 14.191l5.102 5.102c.359.409.404 1.01 0 1.414s-1.005.359-1.414 0l-5.102-5.102c-.696.482-1.408.878-2.226 1.116a7.03 7.03 0 0 1-8.213-3.56a7.03 7.03 0 0 1-.721-3.834a7.02 7.02 0 0 1 1.8-4.049a7.03 7.03 0 0 1 3.84-2.153a7.05 7.05 0 0 1 4.49.627a7.03 7.03 0 0 1 3.56 8.213c-.238.818-.634 1.53-1.116 2.226M9.517 5.024a5 5 0 0 0-2.888 1.285c-3.532 3.228-.904 9.121 3.854 8.667a5 5 0 0 0 2.888-1.285c3.532-3.228.904-9.121-3.854-8.667',
  filter: 'M9.741 18.966c-.842-.226-.996-1.396-.241-1.832c.175-.101.302-.121.5-.134h4c.451.03.844.288.966.741c.176.656-.327 1.217-.966 1.259h-4Zm-3-6C5.643 12.672 5.796 11.079 7 11h10c.543.036 1 .428 1 1s-.457.964-1 1H7Zm-3-6C2.643 6.672 2.796 5.079 4 5h16c.543.036 1 .428 1 1s-.457.964-1 1H4Z',
};
const icon = n => `<svg class="i" viewBox="0 0 24 24" aria-hidden="true"><path d="${I[n]}"/></svg>`;
SOME.icon = icon;
SOME.card = f => { const s = SOME.save(f); return s ? `<div class="card" data-f="${f}"><img src="${SOME.pic(f)}" width="${s.w}" height="${s.h}" alt="${s.t}"></div>` : ''; };
// each card goes under the shortest column, as the app does it
SOME.columns = (cards, n = 4) => { const cols = Array.from({ length: n }, () => ({ h: 0, c: [] })); for (const c of cards) { const m = c.match(/width="(\d+)" height="(\d+)"/), to = cols.reduce((a, b) => b.h < a.h - .02 ? b : a); to.c.push(c); to.h += (m ? m[2] / m[1] : .66) + .05; } return cols.map(c => `<div class="col">${c.c.join('')}</div>`).join(''); };
class App extends HTMLElement {
  connectedCallback() {
    const pics = (this.getAttribute('pics') || '').split(',').filter(Boolean), t = this.getAttribute('title') || 'All saves';
    const cards = pics.map(SOME.card);
    const spaces = [['Read later', '#9CC8F0'], ['New apartment', '#EBB567'], ['Lisbon trip', '#86D0CC'], ['Ideas', '#F0A8C8'], ['Recipes', '#9CCFA7'], ['Work', '#C6B0EA']];
    this.removeAttribute('title');
    this.innerHTML = `<div class="app" role="img" aria-label="The Somewhere library window"><div class="caps"><i></i><i></i><i></i></div><div class="side"><div class="lights"><i></i><i></i><i></i></div><span class="brand">${SOME.wisp('#2858CC')}Somewhere</span>
      ${[['all', 'All saves', 338], ['inbox', 'Unsorted', 12], ['star', 'Favorites', 24], ['tag', 'Tags', '']].map(([i, n, c]) => `<div class="row${n === t ? ' on' : ''}">${icon(i)}${n}<b>${c}</b></div>`).join('')}
      <div class="head">Spaces</div>${spaces.map(([n, c]) => `<div class="row${n === t ? ' on' : ''}"><span class="dot" style="background:${c}"></span>${n}</div>`).join('')}</div>
      <div class="sheet" style="height:${this.getAttribute('height') || 560}px"><div class="bar"><h4>${t}</h4><span class="n">${this.getAttribute('count') || 338}</span><div class="find">${icon('find')}<span>${this.getAttribute('query') || 'Search'}</span></div><div class="filters">${icon('filter')}Filters</div></div><div class="grid">${SOME.columns(cards)}</div></div></div>`;
  }
}
customElements.define('some-app', App);
class Os extends HTMLElement {
  connectedCallback() {
    this.setAttribute('role', 'group'); this.setAttribute('aria-label', 'Show the app on'); this.innerHTML = '<i></i><button type="button" data-v="mac">Mac</button><button type="button" data-v="windows">Windows</button>';
    const paint = () => this.querySelectorAll('button').forEach(b => b.setAttribute('aria-pressed', b.dataset.v === document.documentElement.dataset.os));
    this.addEventListener('click', e => { const v = e.target.dataset?.v; if (!v || v === document.documentElement.dataset.os) return; document.documentElement.dataset.os = v; dispatchEvent(new CustomEvent('os', { detail: v })); });
    addEventListener('os', paint); paint();
  }
}
customElements.define('some-os', Os);

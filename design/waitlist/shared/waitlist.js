// The waitlist form and the brand mark, shared by every variant.
// Nothing is stored yet: give WAITLIST_URL an endpoint that takes a POST of {email} and the forms are live.
const WAITLIST_URL = '';

const wisp = (body = '#1D3557', eyes = '#fff') => `<svg viewBox="0 0 120 120" aria-hidden="true"><g class="w-mark"><path fill="#E0432B" d="M89.2 13.5Q89.8 10.3 93 10.9L110.3 14Q113.4 14.6 112.8 17.7L107.3 47Q107 48.7 105.8 47.1L98.5 37.8L85 46.3Q83 47.6 83.4 45.3Z"/></g><path fill="${body}" d="M7.9 90C16 85.7 21.3 77.6 22.8 62.5C24.9 40.8 40.2 24.6 58.1 24.6C71 24.6 81.8 31.8 86 44.5C90.9 38.2 97.7 39.4 97 45.8C99 49.2 96.2 52.5 93.1 53.8Q92.4 57.1 90.6 59.1C92.8 74.3 89.2 94.1 84.4 100.9C79.4 108.3 71.8 109 65 103.1Q61 99.2 57 103C50.6 109.1 42 110.7 35.5 101.4Q32.7 97.1 27.4 99.4C20.4 102 13.3 101 7.3 93.8Q5.3 91.4 7.9 90Z"/><path fill="${eyes}" d="M60.6 40.2C54.4 36 47.9 42.9 49.5 51.2C50.7 57.7 56 61.2 61 58.3C65.8 55.5 66.6 48.4 63.3 43.1C64.7 50.3 56.6 50.9 56 44.8C55.7 42 57.9 39.4 60.6 40.2Z M75.5 35.2C70.6 32.5 65.6 37.6 66.9 44.1C68.3 51.9 75.1 54.8 79 49.9C81.9 46.3 81.1 40.9 78.4 37.7C81 44.1 73.9 44.9 72.4 39.6C71.7 37 73.1 34.8 75.5 35.2Z"/></svg>`;

class Brand extends HTMLElement {
  connectedCallback() {
    this.innerHTML = `<a class="brand" href="#top" aria-label="Somewhere">${wisp(this.getAttribute('body') || undefined, this.getAttribute('eyes') || undefined)}<span>Somewhere</span></a>`;
  }
}
customElements.define('some-brand', Brand);

let count = 0;
class Waitlist extends HTMLElement {
  connectedCallback() {
    const id = this.id ? this.id + '-email' : 'email-' + ++count;
    this.innerHTML = `<form class="waitlist" novalidate>
      <div class="field"><label class="sr" for="${id}">Email address</label>
      <input id="${id}" name="email" type="email" inputmode="email" autocomplete="email" placeholder="you@email.com" aria-describedby="${id}-why">
      <button type="submit"><span class="say">${this.getAttribute('label') || 'Join the waitlist'}</span><span class="wait" aria-hidden="true"></span></button></div>
      <div class="done" role="status"></div><div class="why" id="${id}-why" role="alert"></div></form>`;
    const form = this.firstElementChild, input = form.querySelector('input'), why = form.querySelector('.why'), done = form.querySelector('.done');
    const no = text => {
      why.textContent = text; form.classList.remove('no'); void form.offsetWidth; form.classList.add('no', 'bad'); input.setAttribute('aria-invalid', 'true'); input.focus();
      this.dispatchEvent(new CustomEvent('refused', { bubbles: true }));
    };
    input.addEventListener('input', () => { form.classList.remove('bad'); input.removeAttribute('aria-invalid'); });
    form.addEventListener('submit', async e => {
      e.preventDefault();
      if (form.classList.contains('busy')) return;
      const email = input.value.trim();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) return no(email ? 'That email doesn’t look right' : 'Type your email first');
      form.classList.add('busy');
      try {
        const wait = new Promise(r => setTimeout(r, 600));
        if (WAITLIST_URL) { const r = await fetch(WAITLIST_URL, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email }) }); if (!r.ok) throw 0; }
        await wait;
        done.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.5l4.6 4.6L19.2 7.4"/></svg><span>${this.getAttribute('done') || 'You’re on the list'}</span>`;
        form.classList.add('in');
        this.dispatchEvent(new CustomEvent('joined', { bubbles: true }));
      } catch { no('That didn’t go through. Try again'); } finally { form.classList.remove('busy'); }
    });
  }
}
customElements.define('wait-list', Waitlist);

document.documentElement.dataset.os = /Win/.test(navigator.userAgent) ? 'windows' : 'mac';
window.SOME = {
  wisp,
  still: matchMedia('(prefers-reduced-motion: reduce)').matches,
  pic: f => '../shared/pics/' + f + (f.endsWith('.webp') ? '' : '.webp'),
  save: f => SAVES.find(s => s.f === f + '.webp'),
};

// Standalone visual prototype ONLY. No persistent operations, no network.
const buttons = [...document.querySelectorAll('[data-view]')];
function select(id) {
  for (const b of buttons) {
    const active = b.dataset.view === id;
    document.getElementById(b.dataset.view).hidden = !active;
    if (active) b.setAttribute('aria-current','page'); else b.removeAttribute('aria-current');
  }
}
for (const b of buttons) b.addEventListener('click', () => select(b.dataset.view));
select('v0');
for (const f of document.querySelectorAll('[data-demo-form]')) f.addEventListener('submit',e=>{
  e.preventDefault();
  f.querySelector('[data-feedback]').textContent = 'Example submission for design review; no record changed.';
});

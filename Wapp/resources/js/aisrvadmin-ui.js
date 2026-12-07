// Browser-only theme preference. No application data, transport or rendering.
const root = document.getElementById('ais-app');
if (root) {
  try { root.dataset.theme = localStorage.getItem('aisrvadmin-theme') === 'light' ? 'light' : 'dark'; } catch { root.dataset.theme = 'dark'; }
  root.addEventListener('click', event => {
    if (!event.target.closest('[data-ais-theme]')) return;
    root.dataset.theme = root.dataset.theme === 'light' ? 'dark' : 'light';
    try { localStorage.setItem('aisrvadmin-theme', root.dataset.theme); } catch { /* preference is optional */ }
  });
}

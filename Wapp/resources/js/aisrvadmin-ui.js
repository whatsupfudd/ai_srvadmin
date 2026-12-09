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

// Presentation-only: a narrow screen places the inspector above the list.
// Scroll to the newly swapped inspector, not on filter/overview replacement.
if (root) {
  const observer = new MutationObserver(records => {
    if (!window.matchMedia('(max-width: 1050px)').matches) return;
    for (const record of records) for (const node of record.addedNodes) {
      if (node instanceof Element && node.matches('#ais-activity-detail[data-ais-inspected], #ais-asset-detail[data-ais-inspected]')) {
        node.focus({preventScroll: true});
        node.scrollIntoView({block: 'start', behavior: 'auto'});
        return;
      }
    }
  });
  observer.observe(root, {childList: true, subtree: true});
}

// Focus the returned provisioning editor; narrow layouts stack it above the tree.
// No application state, data fetching or independent transport.
if (root) {
  const adminObserver = new MutationObserver(records => {
    for (const record of records) for (const node of record.addedNodes) {
      if (node instanceof Element && node.matches('#ais-provision-editor[data-ais-admin-open]')) {
        node.focus({preventScroll: true});
        node.scrollIntoView({block: 'nearest', behavior: 'auto'});
        return;
      }
    }
  });
  adminObserver.observe(root, {childList: true, subtree: true});
}

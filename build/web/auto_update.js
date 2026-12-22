(() => {
  const VERSION_KEY = 'renma_web_version';

  async function clearOldCaches() {
    try {
      if ('serviceWorker' in navigator) {
        const registrations = await navigator.serviceWorker.getRegistrations();
        await Promise.all(registrations.map((r) => r.unregister()));
      }
    } catch (_) {}

    try {
      if ('caches' in window) {
        const keys = await caches.keys();
        await Promise.all(keys.map((key) => caches.delete(key)));
      }
    } catch (_) {}
  }

  async function checkForRenmaUpdate() {
    try {
      const response = await fetch(
        `/version.json?t=${Date.now()}`,
        {
          cache: 'no-store',
          headers: {
            'Cache-Control': 'no-cache, no-store, must-revalidate',
            'Pragma': 'no-cache'
          }
        }
      );

      if (!response.ok) return;

      const data = await response.json();
      const newVersion = String(data.version || '').trim();

      if (!newVersion) return;

      const oldVersion = localStorage.getItem(VERSION_KEY);

      if (!oldVersion) {
        localStorage.setItem(VERSION_KEY, newVersion);
        return;
      }

      if (oldVersion !== newVersion) {
        localStorage.setItem(VERSION_KEY, newVersion);

        await clearOldCaches();

        const url = new URL(window.location.href);
        url.searchParams.set('_renma_v', newVersion);

        window.location.replace(url.toString());
      }
    } catch (_) {}
  }

  window.addEventListener('load', () => {
    setTimeout(checkForRenmaUpdate, 1200);
  });

  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') {
      checkForRenmaUpdate();
    }
  });
})();
{{flutter_js}}
{{flutter_build_config}}
// This LAN viewer must always run the version bundled with its presenter.
// Retire caches left behind by older Flutter service-worker builds.
(async () => {
  try {
    if ('serviceWorker' in navigator) {
      const registrations = await navigator.serviceWorker.getRegistrations();
      await Promise.all(registrations.filter(r => r.scope === new URL('./', document.baseURI).href).map(r => r.unregister()));
    }
    if ('caches' in window) {
      const names = await caches.keys();
      await Promise.all(names.filter(name => name.startsWith('flutter-')).map(name => caches.delete(name)));
    }
  } catch (_) { /* HTTP LAN origins may not expose service workers/caches. */ }
  const build = '__LOCAL_PRESENTER_VIEWER_BUILD__';
  for (const candidate of _flutter.buildConfig.builds) {
    if (candidate.mainJsPath) {
      candidate.mainJsPath += '?build=' + encodeURIComponent(build);
    }
  }
  _flutter.loader.load({config: {canvasKitBaseUrl: 'canvaskit/'}});
})();

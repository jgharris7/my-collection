{{flutter_js}}
{{flutter_build_config}}

// sw.js keeps the app working offline. Flutter's own service worker is not
// used: it only unregisters itself.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('sw.js');
}
_flutter.loader.load();

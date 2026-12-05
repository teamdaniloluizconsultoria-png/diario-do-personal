/* Diário do Personal — Service Worker
   Só cuida das notificações push. Não faz cache de páginas (o app sempre carrega a versão mais nova). */
self.addEventListener('install', function(){ self.skipWaiting(); });
self.addEventListener('activate', function(e){ e.waitUntil(self.clients.claim()); });

self.addEventListener('push', function(e){
  var d = {};
  try { d = e.data ? e.data.json() : {}; } catch (err) { d = { body: e.data ? e.data.text() : '' }; }
  var title = d.title || 'Diário do Personal';
  var opts = {
    body: d.body || '',
    icon: '/login/icon-192.png',
    badge: '/login/icon-192.png',
    tag: d.tag || undefined,
    renotify: !!d.tag,
    data: { url: d.url || '/login/' }
  };
  e.waitUntil(self.registration.showNotification(title, opts));
});

/* Ao tocar: abre o app (ou traz para a frente o que já está aberto) na aba da notificação,
   por exemplo /login/?aba=aulas no lembrete do treino. */
self.addEventListener('notificationclick', function(e){
  e.notification.close();
  var url = (e.notification.data && e.notification.data.url) || '/login/';
  if (!/^\/login\/(\?aba=[a-z]{2,12})?$/.test(url)) url = '/login/';
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function(list){
    for (var i = 0; i < list.length; i++) {
      var c = list[i];
      if (c.url.indexOf('/login') !== -1 && 'focus' in c) {
        try { c.postMessage({ tipo: 'abrir', url: url }); } catch (err) {}
        return c.focus();
      }
    }
    if (self.clients.openWindow) return self.clients.openWindow(url);
  }));
});

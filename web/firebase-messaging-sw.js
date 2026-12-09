/* Service Worker for Czytella Web Push (czytella.pl) */

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', (event) => {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (_) {
    payload = { notification: { title: 'Czytella', body: event.data ? event.data.text() : '' } };
  }

  const notif = payload.notification || {};
  const data = payload.data || {};
  const fcmOptions = payload.fcmOptions || {};

  const title = notif.title || data.senderName || 'Czytella';
  const body = notif.body || data.message || 'Masz nową wiadomość na Czytelli.';
  const targetUrl =
    fcmOptions.link ||
    data.url ||
    (data.conversationId
      ? '/?chat=' + encodeURIComponent(data.conversationId)
      : '/');

  const options = {
    body,
    icon: notif.icon || '/icons/Icon-192.png',
    badge: notif.badge || '/favicon.png',
    tag: notif.tag || data.conversationId || 'czytella-notification',
    renotify: true,
    vibrate: [100, 50, 100],
    data: {
      ...data,
      url: targetUrl,
    },
  };

  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = (event.notification && event.notification.data) || {};
  const rawUrl =
    data.url ||
    (data.conversationId
      ? '/?chat=' + encodeURIComponent(data.conversationId)
      : '/');

  const targetUrl = new URL(rawUrl, self.location.origin).href;

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then((clientList) => {
        for (const client of clientList) {
          if (client.url.startsWith(self.location.origin) && 'focus' in client) {
            return client.focus().then((focused) => {
              if (focused && 'navigate' in focused) {
                return focused.navigate(targetUrl);
              }
              return focused;
            });
          }
        }
        if (self.clients.openWindow) {
          return self.clients.openWindow(targetUrl);
        }
        return null;
      })
  );
});

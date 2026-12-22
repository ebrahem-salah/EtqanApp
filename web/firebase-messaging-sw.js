importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyAL_uj3aq2hPnRv-x3FAwiZj1F8bD0mCo4',
  authDomain: 'etqan-platform-d9cc6.firebaseapp.com',
  projectId: 'etqan-platform-d9cc6',
  storageBucket: 'etqan-platform-d9cc6.firebasestorage.app',
  messagingSenderId: '474906666849',
  appId: '1:474906666849:web:27c5a142540c7c018d4720',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload?.notification?.title || payload?.data?.title || 'منصة إتقان';
  const body = payload?.notification?.body || payload?.data?.body || 'لديك إشعار جديد';
  const icon = 'https://etqan.ebnywep.com/images/etqan-logo.png';

  return self.registration.showNotification(title, {
    body,
    icon,
    badge: icon,
    dir: 'rtl',
    lang: 'ar',
    data: payload?.data || {},
  });
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const targetUrl = event.notification?.data?.link || 'https://etqan.ebnywep.com/';
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((windowClients) => {
      for (const client of windowClients) {
        if (client.url.startsWith('https://etqan.ebnywep.com') && 'focus' in client) {
          return client.focus();
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(targetUrl);
      }
    })
  );
});

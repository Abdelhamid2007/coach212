// Coach212 : rappels par notification sur le site et l'iPhone (web push).
// Le service worker push-sw.js a sa propre portée (push/) : il ne gêne pas celui de Flutter.
(function () {
  const SCOPE = 'push/';
  const toBytes = (s) => {
    const b64 = s.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((s.length + 3) % 4);
    return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  };
  const registration = async () => {
    const existing = await navigator.serviceWorker.getRegistration(SCOPE);
    if (existing) return existing;
    await navigator.serviceWorker.register('push-sw.js', { scope: SCOPE });
    // ready ne concerne que la page ; on attend l'activation de ce service worker.
    for (let i = 0; i < 50; i++) {
      const r = await navigator.serviceWorker.getRegistration(SCOPE);
      if (r && r.active) return r;
      await new Promise((ok) => setTimeout(ok, 100));
    }
    return navigator.serviceWorker.getRegistration(SCOPE);
  };
  window.coach212Push = {
    supported: () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window,
    // Sur iPhone, les notifications ne marchent que depuis l'app ajoutée à l'écran d'accueil.
    standalone: () => window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true,
    ios: () => /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1),
    permission: () => ('Notification' in window ? Notification.permission : 'denied'),
    // Renvoie l'abonnement en JSON, ou '' si l'utilisateur refuse.
    subscribe: async (vapidKey) => {
      const perm = await Notification.requestPermission();
      if (perm !== 'granted') return '';
      const reg = await registration();
      let sub = await reg.pushManager.getSubscription();
      if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: toBytes(vapidKey) });
      return JSON.stringify(sub.toJSON());
    },
    current: async () => {
      const reg = await navigator.serviceWorker.getRegistration(SCOPE);
      const sub = reg && (await reg.pushManager.getSubscription());
      return sub ? JSON.stringify(sub.toJSON()) : '';
    },
    unsubscribe: async () => {
      const reg = await navigator.serviceWorker.getRegistration(SCOPE);
      const sub = reg && (await reg.pushManager.getSubscription());
      if (!sub) return '';
      const endpoint = sub.endpoint;
      await sub.unsubscribe();
      return endpoint;
    },
  };
})();

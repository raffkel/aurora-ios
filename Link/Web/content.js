// Страницу, открытую по ссылке из другой программы, предлагает Aurora.
(() => {
  const TRIED = 'aurora-link-tried';
  const BANNER_DELAY = 1500;

  const target = () => `aurora://open?url=${encodeURIComponent(location.href)}`;

  // Один раз на сайт в каждой вкладке: после отказа Safari работает как обычно.
  function firstTry() {
    try {
      if (sessionStorage.getItem(TRIED)) return false;
      sessionStorage.setItem(TRIED, '1');
      return true;
    } catch {
      return false; // сайт запретил хранилище: запомнить отказ негде, лучше не спрашивать
    }
  }

  function showBanner() {
    if (!document.body || document.visibilityState !== 'visible') return;
    const host = document.createElement('div');
    host.style.cssText = 'all:initial;position:fixed;left:0;right:0;bottom:16px;z-index:2147483647;display:flex;justify-content:center;pointer-events:none';
    const root = host.attachShadow({ mode: 'closed' });
    root.innerHTML = `<style>
      div{display:flex;pointer-events:auto;border-radius:999px;background:linear-gradient(100deg,#6A58F5,#3F6FE8);box-shadow:0 8px 24px rgba(0,0,0,.3)}
      a,button{font:600 16px/48px -apple-system,sans-serif;color:#fff;text-decoration:none;background:none;border:0;margin:0;min-width:48px}
      a{padding:0 0 0 22px}button{padding:0 8px 0 0}
    </style><div><a>Открыть в Aurora</a><button aria-label="Скрыть">✕</button></div>`;
    const link = root.querySelector('a');
    link.href = target();
    link.addEventListener('click', () => { link.href = target(); });
    root.querySelector('button').addEventListener('click', () => host.remove());
    document.body.append(host);
  }

  async function start() {
    const { enabled = true } = await browser.storage.local.get('enabled');
    // referrer есть у переходов внутри Safari: их начал человек, который остался в нём сам.
    if (!enabled || document.referrer || !firstTry()) return;
    location.href = target();
    setTimeout(showBanner, BANNER_DELAY);
  }

  if (window !== window.top) return;
  browser.runtime.onMessage.addListener((message) => {
    if (message === 'open') location.href = target();
  });
  start().catch((error) => console.error('Aurora:', error));
})();

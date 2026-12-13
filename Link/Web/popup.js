const toggle = document.getElementById('enabled');
const status = document.getElementById('status');

async function openPage() {
  const [tab] = await browser.tabs.query({ active: true, currentWindow: true });
  try {
    await browser.tabs.sendMessage(tab.id, 'open');
    window.close();
  } catch {
    status.textContent = 'Эту страницу передать нельзя. Если это обычный сайт, разрешите расширению доступ к нему и обновите страницу.';
  }
}

browser.storage.local.get('enabled').then(({ enabled = true }) => { toggle.checked = enabled; });
toggle.addEventListener('change', () => browser.storage.local.set({ enabled: toggle.checked }));
document.getElementById('open').addEventListener('click', openPage);

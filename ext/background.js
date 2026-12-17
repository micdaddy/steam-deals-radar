chrome.action.onClicked.addListener(async () => {
  const t = await chrome.tabs.create({ url: 'steamdeals://refresh' });
  setTimeout(() => { chrome.tabs.update(t.id, { url: 'file:///E:/steam-deals-radar/steam_deals.html' }); }, 6500);
});

chrome.action.onClicked.addListener(async () => {
  const tabs = await chrome.tabs.query({ url: 'file:///E:/steam-deals-radar/steam_deals.html*' });
  if (tabs.length) {
    await chrome.tabs.update(tabs[0].id, { active: true });
    chrome.tabs.reload(tabs[0].id);
  } else {
    chrome.tabs.create({ url: 'file:///E:/steam-deals-radar/steam_deals.html' });
  }
});

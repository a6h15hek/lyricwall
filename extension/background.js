// LyricWall Bridge — background worker.
// Adds the tab's Chrome window bounds, posts the state to the Mac app on 127.0.0.1,
// and moves the window when the app asks for it (left third of the ultrawide).
const ENDPOINT = 'http://127.0.0.1:47321/state';

async function windowInfo(windowId) {
  try {
    const w = await chrome.windows.get(windowId);
    return { left: w.left, top: w.top, width: w.width, height: w.height, state: w.state, focused: w.focused };
  } catch (e) {
    return null;
  }
}

async function post(body) {
  try {
    const res = await fetch(ENDPOINT, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
    if (!res.ok) return null;
    return await res.json();
  } catch (e) {
    return null; // LyricWall app not running
  }
}

async function applySnap(windowId, snap) {
  try {
    const w = await chrome.windows.get(windowId);
    if (w.state === 'fullscreen' || w.state === 'minimized') return;
    if (w.state !== 'normal') await chrome.windows.update(windowId, { state: 'normal' });
    await chrome.windows.update(windowId, {
      left: Math.round(snap.left),
      top: Math.round(snap.top),
      width: Math.round(snap.width),
      height: Math.round(snap.height)
    });
  } catch (e) {
    console.warn('LyricWall: could not move the window', e);
  }
}

chrome.runtime.onMessage.addListener((msg, sender) => {
  if (!msg || msg.type !== 'lyricwall-state' || !sender.tab) return;
  const tab = sender.tab;
  (async () => {
    const state = Object.assign({}, msg.state, {
      tabId: tab.id,
      windowId: tab.windowId,
      window: await windowInfo(tab.windowId)
    });
    const reply = await post(state);
    if (reply && reply.snap) await applySnap(tab.windowId, reply.snap);
  })();
});

chrome.tabs.onRemoved.addListener((tabId) => {
  post({ closed: true, tabId });
});

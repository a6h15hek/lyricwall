// LyricWall Bridge — runs on youtube.com and music.youtube.com.
// Every half second it reports the playing video's title and position to the background worker.
(() => {
  const SITE = location.hostname === 'music.youtube.com' ? 'ytmusic' : 'youtube';
  let timer = null;

  const text = (sel) => {
    const el = document.querySelector(sel);
    return el ? el.textContent.trim() : '';
  };

  function pickVideo() {
    if (SITE === 'ytmusic') return document.querySelector('video');
    const onWatch = location.pathname === '/watch';
    const mini = document.querySelector('ytd-miniplayer[active], ytd-app[miniplayer-is-active]');
    if (!onWatch && !mini) return null; // ignore hover previews on the home page
    return document.querySelector('#movie_player video.html5-main-video') ||
           document.querySelector('#movie_player video');
  }

  function meta() {
    let title = '';
    let artist = '';
    try {
      const md = navigator.mediaSession && navigator.mediaSession.metadata;
      if (md) { title = md.title || ''; artist = md.artist || ''; }
    } catch (e) { /* ignore */ }

    let videoTitle = '';
    let channel = '';
    if (SITE === 'ytmusic') {
      videoTitle = text('ytmusic-player-bar .title') || title;
      channel = (text('ytmusic-player-bar .byline').split('•')[0] || '').trim() || artist;
    } else {
      videoTitle = text('ytd-watch-metadata h1') ||
        document.title.replace(/^\(\d+\)\s*/, '').replace(/\s*-\s*YouTube$/, '');
      channel = text('ytd-watch-metadata ytd-channel-name a') ||
        text('#owner ytd-channel-name a') || artist;
    }
    if (!title) title = videoTitle;
    if (!artist) artist = channel;
    return { title, artist, videoTitle, channel };
  }

  function videoId() {
    try { return new URL(location.href).searchParams.get('v') || ''; } catch (e) { return ''; }
  }

  function snapshot() {
    const v = pickVideo();
    if (!v || !(v.currentSrc || v.src)) return null;
    const player = document.querySelector('#movie_player');
    const ad = !!(player && player.classList.contains('ad-showing'));
    const m = meta();
    return {
      site: SITE,
      videoId: videoId(),
      title: m.title,
      artist: m.artist,
      videoTitle: m.videoTitle,
      channel: m.channel,
      duration: isFinite(v.duration) ? v.duration : 0,
      currentTime: v.currentTime || 0,
      paused: v.paused || v.ended || v.muted || v.volume === 0,
      rate: v.playbackRate || 1,
      ad,
      ts: Date.now()
    };
  }

  function stop() {
    if (timer) clearInterval(timer);
    timer = null;
  }

  function send() {
    // The extension was reloaded or removed: this old copy must go quiet.
    if (!chrome.runtime || !chrome.runtime.id) { stop(); return; }
    const state = snapshot();
    if (!state) return;
    try {
      const p = chrome.runtime.sendMessage({ type: 'lyricwall-state', state });
      if (p && p.catch) p.catch(() => {});
    } catch (e) {
      stop();
    }
  }

  timer = setInterval(send, 500);
  ['play', 'pause', 'seeked', 'ratechange', 'loadedmetadata', 'volumechange'].forEach((ev) =>
    document.addEventListener(ev, send, true));
})();

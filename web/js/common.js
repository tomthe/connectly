// Connectly: login session, header & menu, small helpers shared by all pages.
const Connectly = (() => {
  const SESSION_KEY = 'connectly_session';
  const TEXTSIZE_KEY = 'connectly_textsize';

  function store(key, value) {
    try { value === undefined ? localStorage.removeItem(key) : localStorage.setItem(key, JSON.stringify(value)); }
    catch (e) { /* private mode etc. */ }
  }
  function load(key) {
    try { return JSON.parse(localStorage.getItem(key)); } catch (e) { return null; }
  }

  // ---- session: every credential is valid ----
  function randomHex(n) {
    const bytes = new Uint8Array(n / 2);
    crypto.getRandomValues(bytes);
    return Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');
  }
  function nameFromLogin(login) {
    const local = (login || '').split('@')[0].replace(/[._\-+0-9]+/g, ' ').trim();
    if (!local) return 'Dear Friend';
    return local.split(/\s+/).map(w => w[0].toUpperCase() + w.slice(1).toLowerCase()).join(' ');
  }
  function login(loginName) {
    const s = { name: nameFromLogin(loginName), login: loginName, token: 'cx_' + randomHex(24), since: Date.now() };
    store(SESSION_KEY, s);
    return s;
  }
  function session() { return load(SESSION_KEY); }
  function requireLogin() {
    const s = session();
    if (!s || !s.token) { location.replace('index.html'); throw new Error('not logged in'); }
    return s;
  }
  function logout() { store(SESSION_KEY, undefined); location.href = 'index.html'; }

  // ---- helpers ----
  function esc(s) {
    return String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  }
  function fmt(n) { return Math.round(n).toLocaleString('en-US'); }
  function initials(name) {
    const words = name.replace(/"[^"]*"/g, '').replace(/[^\p{L}\s]/gu, '').split(/\s+/).filter(Boolean);
    return (words.length > 1 ? words[0][0] + words[words.length - 1][0] : (words[0] || '?').slice(0, 2)).toUpperCase();
  }
  function colorFor(text) {
    const colors = ['#1f6f78', '#e8684a', '#8a5a9e', '#3d8b4f', '#c2862b', '#3a6ea5', '#b04a6b'];
    let h = 0;
    for (const c of text) h = (h * 31 + c.charCodeAt(0)) >>> 0;
    return colors[h % colors.length];
  }

  // <img> that turns into an initials circle when the file is missing
  function avatar(person, cls = '') {
    const name = person.name;
    const src = person.photo || '';
    if (!src) return `<span class="avatar ${cls}" style="background:${colorFor(name)}">${esc(initials(name))}</span>`;
    return `<img class="avatar ${cls}" src="${esc(src)}" alt="${esc(name)}"
      data-fallback="avatar" data-initials="${esc(initials(name))}" data-color="${colorFor(name)}">`;
  }
  // <img> that turns into an emoji placeholder when the file is missing
  function picture(src, emoji, caption, cls = '') {
    return `<img class="${cls}" src="${esc(src)}" alt="${esc(caption)}"
      data-fallback="picture" data-emoji="${esc(emoji)}" data-caption="${esc(caption)}">`;
  }
  function onImageError(e) {
    const img = e.target;
    if (img.tagName !== 'IMG' || !img.dataset.fallback) return;
    const div = document.createElement('div');
    if (img.dataset.fallback === 'avatar') {
      div.className = img.className;
      div.style.background = img.dataset.color;
      div.textContent = img.dataset.initials;
    } else {
      div.className = img.className + ' ph';
      div.innerHTML = `<div class="emoji">${esc(img.dataset.emoji)}</div><div>${esc(img.dataset.caption)}</div>`;
    }
    img.replaceWith(div);
  }
  document.addEventListener('error', onImageError, true);

  function toast(text, ms = 3500) {
    const t = document.createElement('div');
    t.className = 'toast';
    t.textContent = text;
    document.body.appendChild(t);
    setTimeout(() => t.remove(), ms);
  }
  function modal(title, html) {
    const back = document.createElement('div');
    back.className = 'modal-back';
    back.innerHTML = `<div class="modal" role="dialog"><h3>${esc(title)}</h3>${html}
      <p style="text-align:right;margin-bottom:0"><button class="btn">Got it</button></p></div>`;
    back.addEventListener('click', e => { if (e.target === back || e.target.matches('.btn')) back.remove(); });
    document.body.appendChild(back);
  }

  // ---- text size ----
  function setTextSize(n) {
    document.documentElement.dataset.textsize = n;
    store(TEXTSIZE_KEY, n);
    document.querySelectorAll('.textsize button').forEach(b => b.classList.toggle('on', +b.dataset.size === n));
  }
  document.documentElement.dataset.textsize = load(TEXTSIZE_KEY) || 0;

  // ---- header with menu ----
  function renderHeader(active) {
    const s = session();
    const el = document.getElementById('site-header');
    const link = (href, label, key, cls = '') =>
      `<a href="${href}" class="${cls} ${active === key ? 'active' : ''}">${label}</a>`;
    el.className = 'site-header';
    el.innerHTML = `
      <a class="logo" href="feed.html">connectly<span>.</span></a>
      <nav>
        ${link('feed.html', '🏠 Feed', 'feed', 'hide-sm')}
        ${link('profile.html?id=me', '🙂 ' + esc(s ? s.name.split(' ')[0] : 'Me'), 'me', 'hide-sm')}
        ${link('ads.html', '📣 Advertise', 'ads', 'hide-sm')}
        <div class="textsize hide-sm" title="Text size">
          <button data-size="0">A</button><button data-size="1">A+</button><button data-size="2">A++</button>
        </div>
        <div class="menu">
          <button class="menu-toggle" aria-label="Menu">☰ Menu</button>
          <div class="menu-panel">
            <a href="feed.html">🏠 News feed</a>
            <a href="profile.html?id=me">🙂 My profile</a>
            <a href="profile.html">🎲 Visit a random member</a>
            <hr>
            <a href="ads.html" class="highlight">📣 Advertising &amp; Ads Manager</a>
            <a href="#" data-action="business">💼 Connectly for Business</a>
            <hr>
            <a href="#" data-action="settings">⚙️ Settings &amp; privacy</a>
            <a href="#" data-action="help">❓ Help (call my grandson)</a>
            <a href="#" data-action="logout">🚪 Log out</a>
          </div>
        </div>
      </nav>`;
    const menu = el.querySelector('.menu');
    el.querySelector('.menu-toggle').addEventListener('click', e => { e.stopPropagation(); menu.classList.toggle('open'); });
    document.addEventListener('click', () => menu.classList.remove('open'));
    el.querySelectorAll('.textsize button').forEach(b => b.addEventListener('click', () => setTextSize(+b.dataset.size)));
    setTextSize(+document.documentElement.dataset.textsize);
    el.querySelectorAll('[data-action]').forEach(a => a.addEventListener('click', e => {
      e.preventDefault();
      const act = a.dataset.action;
      if (act === 'logout') logout();
      if (act === 'business') location.href = 'ads.html';
      if (act === 'settings') modal('Settings & privacy',
        '<p>Your privacy is very important to us. That is why we only share your data with advertisers ' +
        'in <b>aggregated</b> form - as audience sizes in the Ads Manager.</p><p class="muted small">' +
        'Anyone can see those numbers. Just saying.</p>');
      if (act === 'help') modal('Help', '<p>Have you tried turning it off and on again?</p>' +
        '<p>If that does not help: press the big <b>☰ Menu</b> button at the top right. Everything is in there.</p>');
    }));
  }

  return { login, session, requireLogin, logout, esc, fmt, avatar, picture, toast, modal, renderHeader, store, load };
})();

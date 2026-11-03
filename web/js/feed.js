// News feed: posts, sponsored posts, sidebars.
const me = Connectly.requireLogin();
const { esc, avatar, picture } = Connectly;
const meAsPerson = { name: me.name };

Connectly.renderHeader('feed');

const welcome = new URLSearchParams(location.search).get('welcome');
if (welcome) {
  Connectly.toast(`Welcome back, ${welcome}! You have 3 new grandchild photos to like.`);
  history.replaceState(null, '', 'feed.html');
}

const profileLink = id => `profile.html?id=${id}`;

function commentHTML(c) {
  const p = c.by === 'me' ? meAsPerson : PEOPLE[c.by];
  const href = c.by === 'me' ? 'profile.html?id=me' : profileLink(c.by);
  return `<div class="comment">
      <a href="${href}">${avatar(p, 'small')}</a>
      <div class="bubble"><a href="${href}">${esc(p.name)}</a><div>${esc(c.text)}</div></div>
    </div>`;
}

function postHTML(post) {
  const p = post.by === 'me' ? meAsPerson : PEOPLE[post.by];
  const href = post.by === 'me' ? 'profile.html?id=me' : profileLink(post.by);
  return `<article class="card post" data-id="${post.id}">
    <div class="post-head">
      <a href="${href}">${avatar(p)}</a>
      <div><a class="who" href="${href}">${esc(p.name)}</a>
        <div class="meta">${esc(post.time)} · 🌍 Public${p.place ? ' · ' + esc(p.place) : ''}</div></div>
    </div>
    <div class="post-text">${esc(post.text)}</div>
    ${post.img ? picture(post.img, post.emoji, post.caption, 'post-img') : ''}
    <div class="post-stats"><span>👍❤️ <span class="likes">${post.likes}</span></span>
      <span>${post.comments.length} comments</span></div>
    <div class="post-actions">
      <button class="like">👍 Like</button>
      <button class="comment-btn">💬 Comment</button>
      <button class="call">☎️ Call instead</button>
    </div>
    <div class="comments">
      ${post.comments.map(commentHTML).join('')}
      <form class="comment-form"><input placeholder="Write a comment..."><button class="btn secondary">Send</button></form>
    </div>
  </article>`;
}

function adHTML(ad) {
  const href = ad.href || '#';
  return `<article class="card post ad" data-ad="${ad.id}">
    <div class="post-head">
      ${avatar({ name: ad.brand })}
      <div><span class="who">${esc(ad.brand)}</span>
        <div class="meta sponsored">Sponsored · <button class="why-ad">Why am I seeing this ad?</button></div></div>
    </div>
    <div class="post-text">${esc(ad.text)}</div>
    <a href="${href}" class="ad-link">${picture(ad.img, ad.emoji, ad.brand, 'post-img')}</a>
    <div class="ad-cta">
      <div><div class="url">${esc(ad.url)}</div><div class="headline">${esc(ad.headline)}</div></div>
      <a class="btn secondary ad-link" href="${href}">${esc(ad.cta)}</a>
    </div>
  </article>`;
}

function sideAdHTML(ad) {
  return `<a class="side-ad" data-ad="${ad.id}" href="${ad.href || '#'}">
    ${picture(ad.img, ad.emoji, ad.brand)}
    <div class="headline">${esc(ad.headline)}</div>
    <div class="url">${esc(ad.url)}</div>
  </a>`;
}

// ---- render ----
const allAds = [...ADS, HOUSE_AD];
const adById = Object.fromEntries(allAds.map(a => [a.id, a]));
const userPosts = [];

function renderFeed() {
  const items = [];
  const inFeed = [HOUSE_AD, ADS[0], ADS[1], ADS[5], ADS[2]];
  [...userPosts, ...POSTS].forEach((post, i) => {
    items.push(postHTML(post));
    if (i % 3 === 1 && inFeed.length) items.push(adHTML(inFeed.shift()));
  });
  document.getElementById('feed').innerHTML = items.join('');
}

document.getElementById('me-avatar').innerHTML = avatar(meAsPerson);
document.getElementById('compose').placeholder =
  `What's on your mind, ${me.name.split(' ')[0]}? (Please, no medical updates before breakfast.)`;

const shortcut = (href, icon, label) => `<a class="shortcut" href="${href}"><span class="icon">${icon}</span>${label}</a>`;
document.getElementById('left').innerHTML = `
  ${shortcut('profile.html?id=me', avatar(meAsPerson, 'small'), esc(me.name))}
  ${shortcut('feed.html', '🏠', 'News feed')}
  ${shortcut('#groups', '👥', 'Groups')}
  ${shortcut('#birthdays', '🎂', 'Birthdays')}
  ${shortcut('#memories', '📼', 'Memories (1970s)')}
  ${shortcut('profile.html', '🎲', 'Random member')}
  <hr style="border:none;border-top:1px solid var(--line)">
  ${shortcut('ads.html', '📣', 'Advertise on Connectly')}
  <p class="muted small" style="padding:0 0.6rem">Your groups: Tomato Growers Milwaukee · Caps Lock Survivors ·
    Retired &amp; Still Early · Rostock Sailing Club</p>`;

const sideAds = [ADS[3], ADS[4]];
const friends = ['kenji', 'rosa', 'harold', 'joyce'];
document.getElementById('right').innerHTML = `
  <div class="card promo">
    <div class="small">📣 Connectly for Business</div>
    <h3>Your ad here?</h3>
    <p>Almost 500 million members. See exactly how many you can reach - before you pay.</p>
    <a class="btn" href="ads.html">Open Ads Manager</a>
  </div>
  <div class="card"><div class="sponsored" style="margin-bottom:0.5rem"><b>Sponsored</b></div>
    ${sideAds.map(sideAdHTML).join('')}</div>
  <div class="card"><b>🎂 Birthdays</b><p style="margin:0.4rem 0 0">
    <a href="${profileLink('peggy')}">Peggy O'Brien</a> turns 75 today. She has already shared it 14 times.</p></div>
  <div class="card"><b>People you may know</b>
    ${friends.map(id => `<div style="display:flex;gap:0.6rem;align-items:center;margin-top:0.6rem">
      <a href="${profileLink(id)}">${avatar(PEOPLE[id], 'small')}</a>
      <a href="${profileLink(id)}" style="color:var(--text);font-weight:600;text-decoration:none">${esc(PEOPLE[id].name)}</a>
    </div>`).join('')}</div>`;

renderFeed();

// ---- interactions ----
document.addEventListener('click', e => {
  const post = e.target.closest('.post[data-id]');
  if (e.target.closest('.like') && post) {
    const btn = e.target.closest('.like');
    const n = post.querySelector('.likes');
    const liked = btn.classList.toggle('liked');
    n.textContent = +n.textContent + (liked ? 1 : -1);
  }
  if (e.target.closest('.comment-btn') && post) post.querySelector('.comment-form input').focus();
  if (e.target.closest('.call') && post) {
    Connectly.toast('📞 Ring ring... No answer. They are probably at the early-bird dinner.');
  }
  const why = e.target.closest('.why-ad');
  if (why) {
    const ad = adById[why.closest('[data-ad]').dataset.ad];
    Connectly.modal('Why am I seeing this ad?',
      `<p><b>${esc(ad.brand)}</b> wants to reach people who match:</p><p class="chip">${esc(ad.why)}</p>
       <p>Advertisers never see <i>who</i> you are. They only see <b>how many</b> people match their
       targeting - the "reachable audience" in the Ads Manager.</p>
       <p class="muted small">Curious? <a href="ads.html">Try the Ads Manager yourself.</a></p>`);
  }
  const adLink = e.target.closest('[data-ad] .ad-link, a.side-ad');
  if (adLink && adLink.getAttribute('href') === '#') {
    e.preventDefault();
    Connectly.toast('This is a pretend ad. Your money and your grandchildren are safe. 😉');
  }
  if (e.target.closest('a[href^="#"]:not(.ad-link):not(.side-ad)')) {
    e.preventDefault();
    Connectly.toast('Coming soon. Probably. Our developer is on a cruise.');
  }
});

document.addEventListener('submit', e => {
  if (!e.target.matches('.comment-form')) return;
  e.preventDefault();
  const input = e.target.querySelector('input');
  const text = input.value.trim();
  if (!text) return;
  e.target.insertAdjacentHTML('beforebegin', commentHTML({ by: 'me', text }));
  input.value = '';
});

const compose = document.getElementById('compose');
compose.addEventListener('input', () => {
  const t = compose.value;
  const letters = t.replace(/[^A-Za-z]/g, '');
  document.getElementById('compose-hint').textContent =
    letters.length > 8 && letters === letters.toUpperCase() ? '🔠 It looks like you are SHOUTING. Try the Caps Lock key.' : '';
});
document.getElementById('post-btn').addEventListener('click', () => {
  const text = compose.value.trim();
  if (!text) { Connectly.toast('Your post is empty. Did you forget what you wanted to say? Happens to the best of us.'); return; }
  userPosts.unshift({ id: 'u' + Date.now(), by: 'me', time: 'Just now', likes: 0, text, comments: [] });
  compose.value = '';
  document.getElementById('compose-hint').textContent = '';
  renderFeed();
  setTimeout(() => Connectly.toast('Peggy O\'Brien has shared your post to 14 groups.'), 1500);
});

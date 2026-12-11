// Ads Manager: objective -> audience (live reach estimate from api/reach.php) -> ad -> budget -> buy.
const me = Connectly.requireLogin();
const { esc, fmt } = Connectly;
Connectly.renderHeader('ads');

const API = 'api/';
const $ = id => document.getElementById(id);

const state = {
  objective: 'traffic',
  countries: ['DEU'],
  genders: [],            // [] = all
  ageMin: 20,
  ageMax: 65,             // 65 = "65+"
  interests: [],
  image: null,            // data URL
  mau: null,
  below: false,
};
let OPT = null;           // targeting options from the API
let countryByIso = {};

// cost per 1,000 impressions and result rate per impression, by objective
const PRICING = {
  awareness:  { cpm: 3.5, rate: 1,      unit: 'ad views' },
  traffic:    { cpm: 6,   rate: 0.009,  unit: 'website visits' },
  engagement: { cpm: 5,   rate: 0.02,   unit: 'likes & comments' },
  leads:      { cpm: 9,   rate: 0.002,  unit: 'sign-ups' },
  sales:      { cpm: 12,  rate: 0.0008, unit: 'conversions' },
};

// ---------- options ----------
async function loadOptions() {
  try {
    const r = await fetch(API + 'options.php');
    if (!r.ok) throw new Error('HTTP ' + r.status);
    OPT = await r.json();
  } catch (e) {
    $('api-error').innerHTML = `<div class="card error"><b>Cannot reach the Connectly API</b> (${esc(e.message)}).
      The Ads Manager needs the PHP backend in <code>api/</code> - open this page via a web server with PHP,
      not as a local file.</div>`;
    return;
  }
  countryByIso = Object.fromEntries(OPT.countries.map(c => [c.iso3, c]));
  renderObjectives();
  renderRegions();
  renderAge();
  renderInterests();
  renderLocations();
  updateEstimate();
}

function renderObjectives() {
  $('objectives').innerHTML = OPT.objectives.map(o => `
    <button class="objective ${o.id === state.objective ? 'on' : ''}" data-obj="${o.id}">
      <div class="r">${esc(o.result)}</div><div class="t">${esc(o.label)}</div><div class="d">${esc(o.description)}</div>
    </button>`).join('');
}
$('objectives').addEventListener('click', e => {
  const b = e.target.closest('[data-obj]');
  if (!b) return;
  state.objective = b.dataset.obj;
  renderObjectives();
  updateEstimate();
});

// ---------- locations ----------
function renderRegions() {
  $('region-add').innerHTML = '<option value="">+ Add a whole region...</option>' +
    '<option value="*">🌍 All countries</option>' +
    OPT.regions.map(r => `<option>${esc(r)}</option>`).join('');
}
function renderLocations() {
  $('loc-chips').innerHTML = state.countries.length
    ? state.countries.map(c => `<span class="chip">${esc(countryByIso[c].name)}<button data-rm="${c}" aria-label="remove">×</button></span>`).join('')
    : '<span class="muted small">No locations selected.</span>';
}
function addCountries(isos) {
  state.countries = [...new Set([...state.countries, ...isos])];
  renderLocations();
  updateEstimate();
}
$('loc-chips').addEventListener('click', e => {
  const b = e.target.closest('[data-rm]');
  if (!b) return;
  state.countries = state.countries.filter(c => c !== b.dataset.rm);
  renderLocations();
  updateEstimate();
});
$('loc-clear').addEventListener('click', () => { state.countries = []; renderLocations(); updateEstimate(); });
$('region-add').addEventListener('change', e => {
  const r = e.target.value;
  if (!r) return;
  addCountries(OPT.countries.filter(c => r === '*' || c.region === r).map(c => c.iso3));
  e.target.value = '';
});

let suggestions = [];
let hl = 0;
function showSuggestions() {
  const q = $('loc-search').value.trim().toLowerCase();
  const box = $('loc-suggest');
  if (!q || !OPT) { box.hidden = true; return; }
  suggestions = OPT.countries
    .filter(c => !state.countries.includes(c.iso3) &&
      (c.name.toLowerCase().includes(q) || c.iso3.toLowerCase() === q))
    .sort((a, b) => a.name.toLowerCase().indexOf(q) - b.name.toLowerCase().indexOf(q))
    .slice(0, 8);
  hl = 0;
  box.innerHTML = suggestions.length
    ? suggestions.map((c, i) => `<div data-iso="${c.iso3}" class="${i === hl ? 'hl' : ''}">${esc(c.name)}
        <small>· country · ${esc(c.region)}</small></div>`).join('')
    : '<div class="muted">No matching country</div>';
  box.hidden = false;
}
function pickSuggestion(iso) {
  addCountries([iso]);
  $('loc-search').value = '';
  $('loc-suggest').hidden = true;
  $('loc-search').focus();
}
$('loc-search').addEventListener('input', showSuggestions);
$('loc-search').addEventListener('keydown', e => {
  const box = $('loc-suggest');
  if (box.hidden || !suggestions.length) return;
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
    e.preventDefault();
    hl = (hl + (e.key === 'ArrowDown' ? 1 : -1) + suggestions.length) % suggestions.length;
    box.querySelectorAll('[data-iso]').forEach((d, i) => d.classList.toggle('hl', i === hl));
  }
  if (e.key === 'Enter') { e.preventDefault(); pickSuggestion(suggestions[hl].iso3); }
  if (e.key === 'Escape') box.hidden = true;
});
$('loc-suggest').addEventListener('mousedown', e => {
  const d = e.target.closest('[data-iso]');
  if (d) { e.preventDefault(); pickSuggestion(d.dataset.iso); }
});
$('loc-search').addEventListener('blur', () => setTimeout(() => { $('loc-suggest').hidden = true; }, 150));

// ---------- age & gender ----------
const ageLabel = a => a === OPT.age.max && OPT.age.max_is_open ? `${a}+` : `${a}`;

function renderAge() {
  if (!OPT.age) { $('age-block').hidden = true; return; }
  const step = OPT.age.step || 1;
  const lower = Array.from({ length: (OPT.age.max - OPT.age.min) / step + 1 }, (_, i) => OPT.age.min + i * step);
  const upper = lower.map(a => a === OPT.age.max ? a : a + step - 1);   // 20-24, ..., 60-64, 65+
  const opts = ages => ages.map(a => `<option value="${a}">${ageLabel(a)}</option>`).join('');
  $('age-min').innerHTML = opts(lower);
  $('age-max').innerHTML = opts(upper);
  state.ageMin = OPT.age.min;
  state.ageMax = OPT.age.max;
  $('age-min').value = state.ageMin;
  $('age-max').value = state.ageMax;
}
function onAge(e) {
  let min = +$('age-min').value;
  let max = +$('age-max').value;
  if (min > max) {   // keep the range valid: move the other end to the same age group
    const step = OPT.age.step || 1;
    if (e.target.id === 'age-min') max = min === OPT.age.max ? min : min + step - 1;
    else min = max === OPT.age.max ? max : max - step + 1;
    $('age-min').value = min;
    $('age-max').value = max;
  }
  state.ageMin = min;
  state.ageMax = max;
  updateEstimate();
}
$('age-min').addEventListener('change', onAge);
$('age-max').addEventListener('change', onAge);

$('gender').addEventListener('click', e => {
  const b = e.target.closest('[data-g]');
  if (!b) return;
  $('gender').querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b));
  state.genders = b.dataset.g === 'all' ? [] : [b.dataset.g];
  updateEstimate();
});

// ---------- interests ----------
function renderInterests() {
  const q = $('int-search').value.trim().toLowerCase();
  const byCat = {};
  OPT.interests
    .filter(i => !q || i.label.toLowerCase().includes(q) || state.interests.includes(i.id))
    .forEach(i => (byCat[i.category] ||= []).push(i));
  $('interests').innerHTML = Object.entries(byCat).map(([cat, list]) =>
    `<div class="icat">${esc(cat)}</div>` + list.map(i =>
      `<button class="ichip ${state.interests.includes(i.id) ? 'on' : ''}" data-int="${i.id}">${esc(i.label)}</button>`
    ).join('')).join('') || '<p class="muted">No matching interest.</p>';
}
$('int-search').addEventListener('input', renderInterests);
$('interests').addEventListener('click', e => {
  const b = e.target.closest('[data-int]');
  if (!b) return;
  const id = b.dataset.int;
  state.interests = state.interests.includes(id) ? state.interests.filter(x => x !== id) : [...state.interests, id];
  renderInterests();
  updateEstimate();
});

// ---------- reach estimate ----------
let timer = null;
let seq = 0;

function targeting() {
  const t = { countries: state.countries, genders: state.genders, interests: state.interests };
  if (OPT && OPT.age) { t.age_min = state.ageMin; t.age_max = state.ageMax; }
  return t;
}

function updateEstimate() {
  clearTimeout(timer);
  $('mau').classList.add('loading');
  timer = setTimeout(fetchEstimate, 350);
  renderSummary();
}

async function fetchEstimate() {
  const mySeq = ++seq;
  $('panel-error').innerHTML = '';
  if (!state.countries.length) {
    state.mau = null;
    showEstimate();
    $('mau-note').textContent = 'Add at least one location.';
    return;
  }
  try {
    const r = await fetch(API + 'reach.php', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ access_token: me.token, objective: state.objective, targeting: targeting() }),
    });
    const res = await r.json();
    if (mySeq !== seq) return;           // a newer request is on its way
    if (!r.ok) throw new Error(res.error ? res.error.message : 'HTTP ' + r.status);
    state.mau = res.estimate_mau;
    state.below = res.below_minimum;
  } catch (e) {
    if (mySeq !== seq) return;
    state.mau = null;
    $('panel-error').innerHTML = `<div class="error">${esc(e.message)}</div>`;
  }
  showEstimate();
}

function showEstimate() {
  const mau = state.mau;
  $('mau').classList.remove('loading');
  $('mau').textContent = mau == null ? '-' : (state.below ? '< ' + fmt(mau) : fmt(mau));
  $('mau-note').textContent = mau == null ? '' : state.below
    ? 'Your audience is too specific for your ads to be shown. Try a broader selection.'
    : mau < 20000 ? 'Your audience is quite specific.' : mau > 20e6 ? 'Your audience is broad.' : 'Your audience is defined.';
  // needle: log scale from 1,000 (left) to 100 million (right)
  const pos = mau == null ? 50 : Math.min(100, Math.max(0, (Math.log10(mau) - 3) / 5 * 100));
  $('needle').style.left = `calc(${pos}% - 2px)`;
  renderBudget();
  renderSummary();
}

// ---------- ad creative & preview ----------
function renderPreview() {
  const img = state.image
    ? `<img class="post-img" src="${state.image}" alt="">`
    : '<div class="ph post-img"><div class="emoji">🖼️</div><div>Your image here</div></div>';
  let host = 'example.com';
  try { host = new URL($('ad-url').value).hostname; } catch (e) { /* keep default */ }
  $('preview').innerHTML = `<div class="post">
    <div class="post-head"><span class="avatar" style="background:var(--coral)">${esc(me.name[0] || '?')}</span>
      <div><b>${esc(me.name)}</b><div class="meta sponsored">Sponsored</div></div></div>
    <div class="post-text">${esc($('ad-text').value)}</div>
    ${img}
    <div class="ad-cta"><div><div class="url">${esc(host)}</div><div class="headline">${esc($('ad-headline').value)}</div></div>
      <span class="btn secondary">${esc($('ad-cta').value)}</span></div></div>`;
}
['ad-text', 'ad-headline', 'ad-cta', 'ad-url'].forEach(id => $(id).addEventListener('input', renderPreview));

// downscale uploads so the receipt page can keep them in localStorage
$('ad-image').addEventListener('change', e => {
  const file = e.target.files[0];
  if (!file) return;
  const img = new Image();
  img.onload = () => {
    const scale = Math.min(1, 800 / Math.max(img.width, img.height));
    const c = document.createElement('canvas');
    c.width = Math.round(img.width * scale);
    c.height = Math.round(img.height * scale);
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    state.image = c.toDataURL('image/jpeg', 0.8);
    URL.revokeObjectURL(img.src);
    $('upload-label').innerHTML = `<img src="${state.image}" alt=""><br>${esc(file.name)} · click to change`;
    renderPreview();
  };
  img.onerror = () => Connectly.toast('That does not look like an image. Is it a photo of a photo?');
  img.src = URL.createObjectURL(file);
});

// ---------- budget ----------
const today = new Date();
const iso = d => d.toISOString().slice(0, 10);
$('start').value = iso(today);
$('end').value = iso(new Date(today.getTime() + 7 * 864e5));

function budgetInfo() {
  const amount = Math.max(0, +$('budget').value || 0);
  const days = Math.max(1, Math.round((new Date($('end').value) - new Date($('start').value)) / 864e5) || 1);
  const lifetime = $('budget-type').value === 'lifetime';
  return { amount, days, lifetime, total: lifetime ? amount : amount * days, daily: lifetime ? amount / days : amount };
}

function renderBudget() {
  const b = budgetInfo();
  $('budget-summary').textContent = b.lifetime
    ? `You will spend up to €${b.total.toFixed(2)} over ${b.days} days (about €${b.daily.toFixed(2)} per day).`
    : `You will spend up to €${b.amount.toFixed(2)} per day for ${b.days} days: €${b.total.toFixed(2)} in total.`;

  const p = PRICING[state.objective];
  if (state.mau == null || state.below) { $('est').innerHTML = ''; return; }
  const cpm = p.cpm * (state.mau < 50000 ? 1.6 : 1);           // small audiences are pricier
  const impressions = Math.min(b.daily / cpm * 1000, state.mau * 1.5);
  const results = impressions * p.rate;
  const lo = Math.max(0, results * 0.6), hi = results * 1.4;
  const rng = (a, z) => a < 10 ? `${Math.floor(a)}-${Math.ceil(z)}` : `${fmt(signif(a))}-${fmt(signif(z))}`;
  $('est').innerHTML = `<div class="muted small">Estimated daily results</div>
    <b>${rng(lo, hi)}</b> ${esc(p.unit)}<div class="muted small">at a daily budget of €${b.daily.toFixed(2)}</div>`;
}
function signif(x) { const f = 10 ** (Math.floor(Math.log10(x)) - 1); return Math.round(x / f) * f; }
['budget', 'budget-type', 'start', 'end'].forEach(id => $(id).addEventListener('input', () => { renderBudget(); renderSummary(); }));

// ---------- summary & buy ----------
function audienceText() {
  const cs = state.countries.map(c => countryByIso[c] ? countryByIso[c].name : c);
  const where = cs.length > 6 ? `${cs.slice(0, 5).join(', ')} and ${cs.length - 5} more` : cs.join(', ') || '(none)';
  const who = state.genders.length ? (state.genders[0] === 'female' ? 'Women' : 'Men') : 'All genders';
  const age = OPT && OPT.age ? `, age ${state.ageMin}-${ageLabel(state.ageMax)}` : '';
  const ints = state.interests.map(i => OPT.interests.find(x => x.id === i).label);
  return { where, who: who + age, ints: ints.length ? ints.join(' OR ') : 'Everyone' };
}

function renderSummary() {
  if (!OPT) return;
  const a = audienceText();
  const b = budgetInfo();
  const obj = OPT.objectives.find(o => o.id === state.objective);
  $('summary').innerHTML = `
    <tr><td>Campaign</td><td>${esc($('campaign-name').value)}</td></tr>
    <tr><td>Objective</td><td>${esc(obj.label)} (${esc(obj.result)})</td></tr>
    <tr><td>Locations</td><td>${esc(a.where)}</td></tr>
    <tr><td>People</td><td>${esc(a.who)}</td></tr>
    <tr><td>Interests</td><td>${esc(a.ints)}</td></tr>
    <tr><td>Reachable audience</td><td>${state.mau == null ? '-' : (state.below ? '< ' : '') + fmt(state.mau)}</td></tr>
    <tr><td>Budget</td><td>€${b.total.toFixed(2)} (${b.days} days)</td></tr>`;
  document.querySelectorAll('.steps a').forEach(s => {
    const done = { objective: true, audience: state.countries.length > 0, creative: $('ad-text').value.trim() !== '',
                   budget: b.total > 0, buy: false }[s.dataset.step];
    s.classList.toggle('done', done);
  });
}
$('campaign-name').addEventListener('input', renderSummary);

$('buy').addEventListener('click', () => {
  const b = budgetInfo();
  const problems = [];
  if (!state.countries.length) problems.push('choose at least one location');
  if (state.mau == null) problems.push('wait for the audience estimate');
  else if (state.below) problems.push('choose a broader audience (it is below 1,000 people)');
  if (!$('ad-text').value.trim()) problems.push('write some text for your ad');
  if (b.total <= 0) problems.push('set a budget');
  if (problems.length) { Connectly.toast('Almost! Please ' + problems.join(', ') + '.', 5000); return; }

  const a = audienceText();
  const order = {
    number: 'CX-' + Date.now().toString(36).toUpperCase(),
    date: new Date().toISOString(),
    buyer: me.name,
    campaign: $('campaign-name').value,
    objective: OPT.objectives.find(o => o.id === state.objective).label,
    audience: a,
    mau: state.mau,
    budget: b,
    ad: {
      text: $('ad-text').value, headline: $('ad-headline').value, cta: $('ad-cta').value,
      url: $('ad-url').value, image: state.image,
    },
  };
  Connectly.store('connectly_last_order', order);
  if (!Connectly.load('connectly_last_order') && order.ad.image) {   // image too large for storage
    order.ad.image = null;
    Connectly.store('connectly_last_order', order);
  }
  location.href = 'receipt.html';
});

renderPreview();
renderBudget();
loadOptions();

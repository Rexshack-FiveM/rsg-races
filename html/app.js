// The page with routes, open races and leaderboards, the panel on the screen and the countdown. The server decides everything.
const root = document.getElementById('app')
const hud = document.getElementById('hud')
const count = document.getElementById('count')
const S = { labels: {}, routes: [], config: {}, data: null, kind: 'all', route: 1, laps: 1, fee: 0, minutes: 5, boards: {}, busy: false }
const KINDS = ['all', 'street', 'sea', 'offroad', 'bike', 'sky']
let poll = null, clockTimer = null, countTimer = null, pressed = false

const t = (key, ...args) => {
  let text = S.labels[key] ?? key
  for (const a of args) text = text.replace('%s', () => a)
  return text
}
const money = n => '$' + Number(n || 0).toLocaleString('en-US')
const km = m => (m / 1000).toFixed(1) + ' km'
const time = (ms, digits = 2) => {
  const m = Math.floor(ms / 60000), s = (ms % 60000) / 1000
  const f = 10 ** digits
  return `${m}:${(Math.floor(s * f) / f).toFixed(digits).padStart(digits ? 3 + digits : 2, '0')}`
}

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null) continue
    if (k === 'class') el.className = v
    else if (k === 'text') el.textContent = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-') || k === 'role') el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat()) if (kid) el.append(kid)
  return el
}
function svg(tag, attrs, ...kids) {
  const el = document.createElementNS('http://www.w3.org/2000/svg', tag)
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v)
  el.append(...kids)
  return el
}
const icon = d => svg('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true', class: 'icon' }, svg('path', { d }))
const CLOSE = 'M6 6l12 12M18 6L6 18'
const FLAG = 'M5 21V4h14l-3 4.5 3 4.5H5'

async function post(name, body = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) })
    return (await res.json()) || {}
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}
const close = () => post('close')

function toast(text, good) {
  root.querySelectorAll('.toast').forEach(e => e.remove())
  const el = h('div', { class: 'toast' + (good ? ' good' : ''), text, role: good ? 'status' : 'alert' })
  root.append(el)
  setTimeout(() => el.remove(), 3500)
}

async function refresh() {
  const res = await post('page')
  if (root.hidden || !res.ok) return
  S.data = res
  draw()
}
async function ask(name, body, good) {
  if (S.busy) return
  S.busy = true
  const res = await post(name, body)
  S.busy = false
  if (root.hidden) return
  if (res.ok) { if (good) toast(t(good), true) } else toast(t(res.err || 'err_generic', res.arg ?? ''))
  refresh()
}

const cur = () => S.routes[S.route - 1]
const boardKey = () => S.route + '|' + S.laps
async function loadBoard() {
  const key = boardKey()
  const res = await post('board', { route: S.route, laps: S.laps })
  if (root.hidden) return
  S.boards[key] = res.ok ? res : { list: [], failed: true }
  if (key === boardKey()) draw()
}
function pick(i) {
  S.route = i
  S.laps = cur().laps
  draw()
  root.querySelector('.detail')?.scrollTo(0, 0)
  loadBoard()
}

/* ------------------------------------------------------------ the map of a route */
function map(r) {
  const W = 360, H = 170, pad = 16
  const xs = r.line.map(p => p[0]), ys = r.line.map(p => p[1])
  const x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys)
  const k = Math.min((W - pad * 2) / Math.max(1, x1 - x0), (H - pad * 2) / Math.max(1, y1 - y0))
  const ox = (W - (x1 - x0) * k) / 2, oy = (H - (y1 - y0) * k) / 2
  const pts = r.line.map(([x, y]) => [ox + (x - x0) * k, H - oy - (y - y0) * k])
  const [s, e] = [pts[0], pts[pts.length - 1]]
  const el = svg('svg', { viewBox: `0 0 ${W} ${H}`, class: 'map', role: 'img', 'aria-label': r.name },
    svg('polyline', { points: pts.map(p => p.map(n => n.toFixed(1)).join(',')).join(' '), class: 'line' }),
    ...pts.slice(1, -1).map(p => svg('circle', { cx: p[0], cy: p[1], r: 2, class: 'dot' })))
  if (!r.circuit) el.append(svg('rect', { x: e[0] - 5, y: e[1] - 5, width: 10, height: 10, class: 'end' }))
  el.append(svg('circle', { cx: s[0], cy: s[1], r: 6, class: 'start' }))
  return el
}

/* ------------------------------------------------------------ parts of the page */
const fact = (label, value) => h('div', { class: 'fact' }, h('span', { text: label }), h('b', { text: value }))
const btn = (text, onclick, cls = '', disabled = false) => h('button', { class: 'btn ' + cls, text, onclick, disabled })
function clock(s) { return `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}` }

function choice(label, values, value, show, set) {
  return h('div', { class: 'field' }, h('span', { text: label }), h('div', { class: 'seg', role: 'group', 'aria-label': label },
    values.map(v => h('button', { text: show(v), 'aria-pressed': String(v === value), onclick: () => set(v) }))))
}

function openRace(o, r) {
  const mine = S.data.mine && S.data.mine.id === o.id
  const here = S.data.here.includes(o.route)
  return h('section', { class: 'card open' },
    h('div', { class: 'top' }, h('b', { text: t('open_race') }), h('span', { class: 'chip', text: t('starts_in', clock(o.left)) })),
    h('div', { class: 'facts' }, fact(t('host'), o.host), fact(t('racers'), `${o.count} / ${o.max}`), fact(t('fee'), o.fee ? money(o.fee) : t('free')), r.circuit ? fact(t('laps'), String(o.laps)) : null,
      fact(t('prize_pot'), money(o.count > 1 ? o.fee * o.count : 0))),
    mine && !here ? h('p', { class: 'help', text: t('be_there') }) : null,
    h('div', { class: 'acts' },
      !mine ? btn(o.fee ? t('join_fee', money(o.fee)) : t('join'), () => ask('join', { id: o.id }, 'did_join'), 'go', !!S.data.mine || o.count >= o.max) : null,
      mine && o.mine ? btn(t('begin'), () => ask('begin'), 'go', !here) : null,
      mine ? btn(t('leave'), () => ask('leave')) : null))
}

function setUp(r) {
  const here = S.data.here.includes(S.route), busy = !!S.data.mine
  const input = h('input', { type: 'number', id: 'fee', min: 0, max: S.config.maxFee, step: 50, value: S.fee, oninput: e => { S.fee = Math.max(0, Math.min(S.config.maxFee, Math.floor(Number(e.target.value) || 0))) } })
  const laps = Array.from({ length: S.config.maxLaps }, (_, i) => i + 1)
  return h('section', { class: 'card' },
    h('b', { text: t('set_up') }),
    r.circuit ? choice(t('laps'), laps, S.laps, String, v => { S.laps = v; draw(); if (!S.boards[boardKey()]) loadBoard() }) : null,
    choice(t('starts'), S.config.minutes, S.minutes, v => t('minutes', v), v => { S.minutes = v; draw() }),
    S.config.maxFee > 0 ? h('label', { class: 'field' }, h('span', { text: `${t('fee')} (${t('up_to', money(S.config.maxFee))})` }), input) : null,
    S.config.maxFee > 0 ? h('p', { class: 'help', text: t('prize_help', S.config.three, S.config.four) }) : null,
    h('div', { class: 'acts' },
      btn(t('host_race'), () => ask('host', { route: S.route, laps: S.laps, fee: S.fee, minutes: S.minutes }, 'did_host'), 'go', busy),
      btn(t('solo'), () => ask('solo', { route: S.route, laps: S.laps }), '', busy || !here)),
    !here ? h('p', { class: 'help', text: t('solo_help') }) : null)
}

function leaderboard(r) {
  const b = S.boards[boardKey()]
  const head = h('div', { class: 'top' }, h('b', { text: r.circuit ? t('board_laps', S.laps) : t('board') }), b && b.mine ? h('span', { class: 'chip', text: t('your_best', time(b.mine)) }) : null)
  if (!b) return h('section', { class: 'card' }, head, h('p', { class: 'help', text: '…' }))
  const list = Array.isArray(b.list) ? b.list : []
  if (!list.length) return h('section', { class: 'card' }, head, h('p', { class: 'help', text: t(b.failed ? 'err_generic' : 'board_empty') }))
  return h('section', { class: 'card' }, head, h('ol', { class: 'board' }, list.map((x, i) =>
    h('li', { class: x.me ? 'me' : '' }, h('span', { class: 'n', text: String(i + 1) }), h('span', { class: 'who' }, x.name + (x.me ? ` (${t('you')})` : ''), x.vehicle ? h('small', { text: x.vehicle }) : null), h('b', { text: time(x.time) })))))
}

function draw() {
  if (!S.data) return
  const active = [...root.querySelectorAll('button, input')].indexOf(document.activeElement), said = document.activeElement?.textContent
  const kept = [root.querySelector('.routes')?.scrollTop || 0, root.querySelector('.detail')?.scrollTop || 0]
  const races = Array.isArray(S.data.races) ? S.data.races : []
  S.data.here = Array.isArray(S.data.here) ? S.data.here : []
  const list = S.routes.map((r, i) => [r, i + 1]).filter(([r]) => S.kind === 'all' || r.kind === S.kind)
  const r = cur(), o = races.find(x => x.route === S.route)
  const notes = [r.illegal ? t('note_illegal') : t('note_legal'), t('need_' + r.kind)]
  const toasts = [...root.querySelectorAll('.toast')] // a message stays when the page is drawn again
  root.replaceChildren(
    h('header', { class: 'head' }, h('span', { class: 'logo' }, icon(FLAG)), h('h1', { text: t('title') }), h('button', { class: 'x', title: t('close'), 'aria-label': t('close'), onclick: close }, icon(CLOSE))),
    h('nav', { class: 'tabs', role: 'tablist' }, KINDS.map(k => h('button', { class: 'btn', role: 'tab', text: t('kind_' + k), 'aria-selected': String(S.kind === k), onclick: () => {
      S.kind = k
      const first = S.routes.findIndex(x => k === 'all' || x.kind === k)
      if (k !== 'all' && cur().kind !== k && first >= 0) pick(first + 1); else draw()
    } }))),
    h('div', { class: 'cols' },
      h('div', { class: 'routes' }, list.map(([x, i]) => {
        const open = races.find(q => q.route === i)
        return h('button', { class: 'route', 'aria-current': String(i === S.route), onclick: () => pick(i) },
          h('b', { text: x.name }), h('small', { text: `${t('kind_' + x.kind)} · ${km(x.metres)}` }), open ? h('span', { class: 'chip', text: t('open_short', `${open.count}/${open.max}`) }) : null)
      })),
      h('div', { class: 'detail' },
        h('div', { class: 'top' }, h('h2', { text: r.name }), btn(t('waypoint'), () => post('waypoint', { route: S.route }))),
        map(r),
        h('div', { class: 'facts' }, fact(t('where'), r.area), fact(t('length'), km(r.metres)), fact(t(r.kind === 'sky' ? 'rings' : 'checkpoints'), String(r.points)), fact(t('route_type'), t(r.circuit ? 'circuit' : 'one_way'))),
        h('p', { class: 'help', text: notes.join(' ') }),
        o ? openRace(o, r) : null,
        !o || !S.data.mine ? (o ? null : setUp(r)) : null,
        leaderboard(r))), ...toasts)
  root.querySelector('.routes').scrollTop = kept[0]
  root.querySelector('.detail').scrollTop = kept[1]
  const again = active >= 0 && root.querySelectorAll('button, input')[active] // the keyboard stays where it was
  if (again && again.textContent === said) again.focus({ preventScroll: true })
}

/* ------------------------------------------------------------ the panel */
function panel(d) {
  clearInterval(clockTimer)
  hud.className = ['right', 'left', 'top-left'].includes(d.position) ? d.position : 'right'
  hud.hidden = !d.title || d.hidden === true
  if (hud.hidden) return hud.replaceChildren()
  const timer = d.since !== undefined || d.time ? h('div', { class: 'timer', text: time(d.time || d.since, d.time ? 2 : 1) }) : null
  if (d.since !== undefined) {
    const from = performance.now() - d.since
    clockTimer = setInterval(() => { timer.textContent = time(performance.now() - from, 1) }, 100)
  }
  hud.replaceChildren(h('h3', { text: d.title }), h('div', { class: 'status', text: d.status || '' }), ...[timer].filter(Boolean),
    ...(Array.isArray(d.rows) ? d.rows : []).map(([a, b]) => fact(a, b)),
    ...(Array.isArray(d.results) ? d.results : []).map((x, i) => h('div', { class: 'fact' + (x.me ? ' me' : '') }, h('span', { text: `${i + 1}. ${x.name}` }), h('b', { text: time(x.time) + (x.prize ? ' · ' + money(x.prize) : '') }))))
}
function counter(d) {
  clearTimeout(countTimer)
  count.hidden = !d.text
  count.textContent = d.text || ''
  if (d.last) countTimer = setTimeout(() => { count.hidden = true }, 1200)
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hud') panel(data)
  if (data.action === 'count') counter(data)
  if (data.action === 'close') { root.hidden = true; root.replaceChildren(); clearInterval(poll) }
  if (data.action === 'open') {
    Object.assign(S, { labels: data.labels, routes: data.routes, config: data.config, data: data.data, boards: {}, busy: false, fee: data.config.fee, kind: 'all' })
    S.minutes = S.config.minutes.includes(S.minutes) ? S.minutes : S.config.minutes[0]
    root.hidden = false
    const first = (Array.isArray(data.data.races) ? data.data.races : [])[0]
    pick(data.route || (first && first.route) || 1)
    root.querySelector('.route[aria-current=true]')?.scrollIntoView({ block: 'nearest' })
    clearInterval(poll)
    // Not while somebody types a fee or presses a button: drawing again would take it away.
    poll = setInterval(() => { if (document.activeElement?.id !== 'fee' && !S.busy && !pressed) refresh() }, 3000)
  }
})
window.addEventListener('pointerdown', () => { pressed = true })
for (const ev of ['pointerup', 'pointercancel', 'blur']) window.addEventListener(ev, () => { pressed = false })
window.addEventListener('keydown', e => { if (e.key === 'Escape' && !root.hidden) close() })

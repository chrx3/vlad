// A working Vlad for the page: the history that hangs from the notch, the launcher
// in the middle, the pictures of the screen that fly to it, the drop and the pill.
// What it is made of moves in stage.js; here is what it holds and what the hand does.
import { clamp, smooth, RED } from './stage.js'

const svg = (inside, size = 16) => `<svg viewBox="0 0 ${size} ${size}" aria-hidden="true">${inside}</svg>`
const SIGNS = {
  search: svg('<circle cx="6.800" cy="6.800" r="4.600"/><path d="m10.300 10.300 3.700 3.700"/>'),
  face: svg('<circle cx="8" cy="8" r="6"/><path d="M5.500 9.600a2.900 2.900 0 0 0 5 0M6 6.200v.3M10 6.200v.3"/>'),
  files: svg('<path d="M1.800 12V4.300a1.300 1.300 0 0 1 1.300-1.300h2.700l1.500 1.700h5.600a1.300 1.300 0 0 1 1.300 1.300V12a1.300 1.300 0 0 1-1.300 1.300H3.100A1.300 1.300 0 0 1 1.800 12z"/>'),
  past: svg('<path d="M2.300 8a5.800 5.800 0 1 0 1.700-4.100L2.300 5.600M2.300 2.600v3h3M8 4.900V8l2.200 1.400"/>'),
  close: svg('<path d="m4 4 8 8m0-8-8 8"/>'),
  camera: svg('<path d="M2 5.500V3.800A1.800 1.800 0 0 1 3.800 2h1.700M10.500 2h1.700A1.800 1.800 0 0 1 14 3.800v1.700M14 10.500v1.700a1.800 1.800 0 0 1-1.800 1.800h-1.700M5.500 14H3.800A1.800 1.800 0 0 1 2 12.200v-1.700"/><circle cx="8" cy="8" r="2.400"/>'),
  float: svg('<rect x="1.500" y="2.500" width="10" height="7.500" rx="1.800"/><rect class="full" x="7" y="7" width="7.500" height="6" rx="1.600"/>'),
  dock: svg('<path d="M2.500 2.500h11M8 13.500V5.500m-3.200 3L8 5.300l3.200 3.200"/>'),
  read: svg('<path d="M2 5V3.800A1.800 1.800 0 0 1 3.800 2H5M11 2h1.200A1.800 1.800 0 0 1 14 3.800V5M14 11v1.200a1.800 1.800 0 0 1-1.800 1.800H11M5 14H3.800A1.800 1.800 0 0 1 2 12.200V11M5 6h6M5 8.200h6M5 10.400h3.500"/>'),
  text: svg('<path d="M2.500 4h11M2.500 8h11M2.500 12h6.500"/>'),
  note: svg('<rect x="2.500" y="2.500" width="11" height="11" rx="2"/><path d="M5 6h6M5 9h4"/>'),
  mail: svg('<rect x="1.800" y="3.500" width="12.400" height="9" rx="1.800"/><path d="m2.500 4.700 5.500 4 5.500-4"/>'),
  web: svg('<circle cx="8" cy="8" r="6"/><path d="M2 8h12M8 2c4 3.800 4 8.200 0 12M8 2C4 5.800 4 10.200 8 14"/>'),
  link: svg('<path d="M6.800 9.200a2.600 2.600 0 0 0 3.700 0l2.200-2.200A2.600 2.600 0 0 0 9 3.300L8 4.300M9.200 6.800a2.600 2.600 0 0 0-3.700 0L3.300 9A2.600 2.600 0 0 0 7 12.700l1-1"/>'),
  code: svg('<path d="m3 4.500 3.500 3.500L3 11.500M8.500 11.500H13"/>'),
  image: svg('<rect x="2" y="3" width="12" height="10" rx="1.800"/><path d="m2.500 11.500 3.500-3.500 2.500 2.500 2-2 3 3"/><circle class="full" cx="10.700" cy="6" r=".9"/>'),
  colour: svg('<path d="M8 2.200c2.400 2.800 4 4.800 4 7a4 4 0 0 1-8 0c0-2.200 1.600-4.200 4-7z"/>'),
  place: svg('<path d="M8 14c3-3.200 4.500-5.500 4.500-7.500a4.500 4.500 0 0 0-9 0C3.500 8.500 5 10.800 8 14z"/><circle cx="8" cy="6.500" r="1.500"/>'),
  chat: svg('<path d="M2 7.500C2 5 4.500 3 8 3s6 2 6 4.500S11.500 12 8 12c-.7 0-1.400-.1-2-.2L3 13.200l.6-2.400C2.600 10 2 8.800 2 7.500z"/>'),
  page: svg('<path d="M4 1.800h5l3.200 3.200v7.700a1.500 1.500 0 0 1-1.500 1.500H4.800a1.500 1.500 0 0 1-1.500-1.500V2.500z"/><path d="M9 2v3.200h3"/>'),
  folder: svg('<path d="M1.800 12V4.300A1.300 1.300 0 0 1 3.100 3h3l1.500 1.700h5.300a1.300 1.300 0 0 1 1.300 1.300v6a1.300 1.300 0 0 1-1.300 1.300H3.100A1.300 1.300 0 0 1 1.800 12z"/>'),
  sum: svg('<path d="M3.500 6h9M3.500 10h9"/>'),
  grid: svg('<rect x="3" y="1.800" width="10" height="12.400" rx="1.800"/><path d="M5.500 4.800h5M5.500 8h.1M8 8h.1M10.500 8h.1M5.500 11h.1M8 11h.1M10.500 11h.1"/>'),
  day: svg('<rect x="2" y="3" width="12" height="11" rx="1.800"/><path d="M2 6.500h12M5 1.800v2M11 1.800v2"/>'),
  gear: svg('<circle cx="8" cy="8" r="2.200"/><path d="M8 1.800v2M8 12.200v2M1.800 8h2M12.200 8h2M3.600 3.600 5 5M11 11l1.400 1.400M12.400 3.600 11 5M5 11l-1.400 1.400"/>'),
  lock: svg('<rect x="3" y="7" width="10" height="7" rx="1.800"/><path d="M5 7V5a3 3 0 0 1 6 0v2"/>'),
  moon: svg('<path d="M13 9.700A5.700 5.700 0 0 1 6.300 3 5.700 5.700 0 1 0 13 9.700z"/>'),
  screen: svg('<rect x="2.500" y="3" width="11" height="7.500" rx="1.300"/><path d="M1.200 13h13.600"/>'),
  copies: svg('<rect x="3" y="2.800" width="10" height="11.400" rx="1.800"/><path d="M6 1.800h4v2H6zM5.500 7.500h5M5.500 10.500h3"/>'),
}
const BOARD = '<path d="M9 4.500h6M8.200 5.500H7A1.800 1.800 0 0 0 5.200 7.300v11.400A1.800 1.800 0 0 0 7 20.500h10a1.800 1.800 0 0 0 1.800-1.800V7.300A1.800 1.800 0 0 0 17 5.500h-1.200M9.500 3.500h5a1 1 0 0 1 1 1v1.200a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1V4.500a1 1 0 0 1 1-1zM8.700 11.500h6.600M8.700 15h4.400"/>'

const make = (tag, name, text) => {
  const el = document.createElement(tag)
  if (name) el.className = name
  if (text !== undefined) el.textContent = text
  return el
}
const plain = (t) => t.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
const sign = (name) => { const el = make('i', 'sign'); el.innerHTML = SIGNS[name] ?? SIGNS.text; return el }

// A whole sum, or nothing: + - * / ^ ( ) and percentages, which are of what is
// on their left when added or taken away.
export function sum(text) {
  const all = text.replace(/\s/g, '').replace(/,/g, '.').replace(/×/g, '*').replace(/÷/g, '/')
  if (!/\d/.test(all) || !/^[\d.+\-*/^()%]+$/.test(all)) return null
  let i = 0
  const atom = () => {
    if (all[i] === '-') { i++; return -power() }
    if (all[i] === '(') {
      i++
      const v = add()
      if (all[i++] !== ')') throw 0
      return v
    }
    const m = /^\d*\.?\d+|^\d+\.?/.exec(all.slice(i))
    if (!m) throw 0
    i += m[0].length
    return +m[0]
  }
  const power = () => { const v = atom(); if (all[i] !== '^') return v; i++; return v ** power() }
  const percent = () => { const v = power(); if (all[i] !== '%') return [v, false]; i++; return [v / 100, true] }
  const times = () => {
    let [v, part] = percent()
    while (all[i] === '*' || all[i] === '/') { const by = all[i++], w = percent()[0]; v = by === '*' ? v * w : v / w; part = false }
    return [v, part]
  }
  const add = () => {
    let v = times()[0]
    while (all[i] === '+' || all[i] === '-') { const up = all[i++] === '+' ? 1 : -1, [w, part] = times(); v += up * (part ? v * w : w) }
    return v
  }
  try {
    const v = add()
    return i === all.length && Number.isFinite(v) && /[+\-*/^%]/.test(all.slice(1)) ? v : null
  } catch { return null }
}

// A measure in another one, or nothing: "10 km in miles".
const UNITS = [
  { m: 1, km: 1000, cm: .01, mm: .001, mi: 1609.344, ft: .3048, in: .0254 },
  { kg: 1, g: .001, lb: .45359237, oz: .028349523 },
  { l: 1, ml: .001, gal: 3.785411784 },
]
const NAMED = { mile: 'mi', miles: 'mi', milla: 'mi', millas: 'mi', feet: 'ft', foot: 'ft', pie: 'ft', pies: 'ft', inch: 'in', inches: 'in', pulgada: 'in', pulgadas: 'in', pound: 'lb', pounds: 'lb', libra: 'lb', libras: 'lb', lbs: 'lb', kilo: 'kg', kilos: 'kg', meters: 'm', metros: 'm', litros: 'l', liters: 'l', celsius: 'c', fahrenheit: 'f' }
export function change(text) {
  const m = /^(-?[\d.,]+)\s*°?([a-z]+)\s+(?:in|to|en|a)\s+°?([a-z]+)$/.exec(plain(text))
  if (!m) return null
  const v = parseFloat(m[1].replace(',', '.')), [from, to] = [m[2], m[3]].map((u) => NAMED[u] ?? u)
  if (!Number.isFinite(v) || from === to) return null
  if (from + to === 'cf') return [v * 1.8 + 32, '°F']
  if (from + to === 'fc') return [(v - 32) / 1.8, '°C']
  const of = UNITS.find((k) => Object.hasOwn(k, from) && Object.hasOwn(k, to))
  return of ? [v * of[from] / of[to], to] : null
}

// The last step, where it lives.
const HOME = 5

export function live(s, said, heard) {
  const { root, G, P } = s
  const isle = make('div', 'isle')
  isle.setAttribute('role', 'group')
  isle.setAttribute('aria-label', said.name)
  isle.innerHTML = `<button class="knob" type="button" aria-expanded="false">${svg(BOARD, 24)}</button>
  <div class="glance" aria-hidden="true"></div>
  <div class="inside past"><div class="head"><label>${SIGNS.search}<input type="search" autocomplete="off" spellcheck="false" enterkeyhint="go"></label><span></span><button class="shoot" type="button">${SIGNS.camera}</button><button class="loose" type="button"></button><button class="shut" type="button">${SIGNS.close}</button></div><div class="list" tabindex="-1"></div></div>
  <div class="inside find"><label class="field">${SIGNS.search}<input type="search" autocomplete="off" spellcheck="false" enterkeyhint="go" role="combobox" aria-expanded="false" aria-controls="rows" aria-autocomplete="list"></label><div class="list" id="rows" role="listbox"></div><div class="foot"><span></span><b></b><kbd>↵</kbd></div></div>
  <div class="orbs" role="group"></div>
  <div class="tabs" role="group"></div>
  <div class="catch" hidden><img alt=""><button type="button">${SIGNS.close}</button></div>
  <div class="bars" aria-hidden="true"><i></i><i></i><i></i><i></i></div><p class="said" aria-hidden="true"></p>
  <p class="told" role="status"></p>`
  root.append(isle)
  const $ = (q) => isle.querySelector(q)
  const [knob, glance, past, find, tabs, caught, told] = ['.knob', '.glance', '.past', '.find', '.tabs', '.catch', '.told'].map($)
  const [head, input, list, loose] = ['.head', 'input', '.list', '.loose'].map((q) => past.querySelector(q))
  const [field, rows, foot] = ['input', '.list', '.foot'].map((q) => find.querySelector(q))
  input.placeholder = said.search
  input.setAttribute('aria-label', said.search)
  field.setAttribute('aria-label', said.field)
  rows.setAttribute('aria-label', said.field)
  tabs.setAttribute('aria-label', said.filter)
  $('.shut').setAttribute('aria-label', said.close)
  $('.shoot').setAttribute('aria-label', said.shoot)
  caught.querySelector('button').setAttribute('aria-label', said.close)
  const tell = (text) => { told.textContent = ''; told.textContent = text }

  // ---- the history ----
  const start = Date.now(), DAY = 864e5
  const clips = said.clips.map((c, id) => ({ ...c, id, when: start - c.ago * 60000 }))
  let next = clips.length, filter = 'all', picked = -1, order = [], columns = 3
  const cards = new Map()
  const kind = (c) => (c.image ? 'images' : /^https?:\/\/\S+$/.test(c.text) ? 'links' : 'texts')
  const clock = (t) => new Date(t).toLocaleTimeString(said.lang, { hour: '2-digit', minute: '2-digit', hour12: false })
  const day = (t) => new Date(t).toDateString()
  const newest = () => clips.reduce((a, b) => (b.when > a.when ? b : a))
  const card = (c) => {
    const b = make('button', 'card')
    b.type = 'button'
    if (c.image) {
      const img = new Image()
      img.src = /^(blob|data):/.test(c.image) ? c.image : said.root + c.image
      img.alt = c.text
      img.draggable = false
      b.classList.add('pic')
      b.append(img)
    } else if (/^#[0-9a-f]{6}$/i.test(c.text)) {
      const dot = make('i', 'dye')
      dot.style.background = c.text
      b.append(dot, make('code', '', c.text))
    } else if (kind(c) === 'links') {
      const u = new URL(c.text)
      b.append(make('b', '', u.host.replace(/^www\./, '')), make('span', '', u.pathname === '/' ? '' : u.pathname))
    } else b.append(make(c.code ? 'code' : 'span', '', c.text.length > 400 ? c.text.slice(0, 400) + '…' : c.text))
    // Every card ends in the same foot: the app it came from, and the hour.
    const low = make('small')
    low.append(sign(c.icon ?? 'text'), make('span', '', c.app), make('time', '', clock(c.when)))
    b.append(low)
    b.addEventListener('click', () => take(c, b))
    return b
  }
  const line = (r, i) => {
    const b = make('button', 'row')
    b.type = 'button'
    const words = make('span'), name = make('b')
    // What was found, in bold over a veil.
    const at = r.found ? plain(r.name).indexOf(r.found) : -1
    if (at >= 0) name.append(r.name.slice(0, at), make('mark', '', r.name.slice(at, at + r.found.length)), r.name.slice(at + r.found.length))
    else name.textContent = r.name
    words.append(name)
    if (r.about) words.append(make('small', '', r.about))
    b.append(sign(r.icon), words, make('em', '', r.says))
    b.addEventListener('click', () => r.run(b))
    b.dataset.i = i
    return b
  }
  const away = (r) => (b) => {
    const em = b.querySelector('em')
    em.textContent = said.onmac
    tell(said.onmac)
    setTimeout(() => { em.textContent = r.says }, 1800)
  }
  const thing = (t, q) => { const r = { ...t, found: q, says: said.kinds[t.kind], key: said.open }; r.run = away(r); return r }
  // Another filter or a search moves the cards, it does not swap them.
  const fill = (jump) => {
    const q = plain(input.value.trim()), mac = filter === 'mac'
    const hits = mac ? [] : clips.filter((c) => (filter === 'all' || kind(c) === filter) && plain(c.text + ' ' + c.app).includes(q)).sort((a, b) => b.when - a.when)
    const found = mac || (filter === 'all' && q.length > 1) ? said.things.filter((t) => plain(t.name + ' ' + t.about).includes(q)) : []
    const was = new Map()
    if (!jump && !s.calm.matches) for (const [id, b] of cards) if (b.isConnected) was.set(id, [b.offsetLeft, b.offsetTop - list.scrollTop])
    list.replaceChildren()
    list.scrollTop = 0
    order = []
    pick(-1)
    if (!hits.length && !found.length) {
      list.append(make('p', 'none', said.none))
      return
    }
    const today = day(Date.now()), before = day(Date.now() - DAY)
    let last, wall
    for (const c of hits) {
      const d = day(c.when)
      if (d !== last) {
        last = d
        wall = make('div', 'wall')
        wall.style.setProperty('--n', columns)
        list.append(make('h3', '', d === today ? said.today : d === before ? said.yesterday : new Date(c.when).toLocaleDateString(said.lang, { day: 'numeric', month: 'long' })), wall)
      }
      if (!cards.has(c.id)) cards.set(c.id, card(c))
      const b = cards.get(c.id)
      wall.append(b)
      order.push(b)
    }
    if (found.length) {
      list.append(make('h3', '', said.onyour))
      for (const t of found.slice(0, mac ? 20 : 6)) { const b = line(thing(t, q)); list.append(b); order.push(b) }
    }
    if (jump || s.calm.matches || view !== 'past') return
    for (const c of hits) {
      const b = cards.get(c.id), old = was.get(c.id), [x, y] = [b.offsetLeft, b.offsetTop]
      if (old && (old[0] !== x || old[1] !== y)) {
        // One that stays in its row or its column slides; one that changes both fades.
        const along = Math.abs(old[0] - x) < 2 || Math.abs(old[1] - y) < 2
        b.animate(along ? [{ transform: `translate(${old[0] - x}px,${old[1] - y}px)` }, { transform: 'none' }] : [{ opacity: 0, transform: `translateX(${old[1] < y ? -24 : 24}px)` }, { opacity: 1, transform: 'none' }], { duration: 420, easing: 'cubic-bezier(.2, 1.15, .35, 1)' })
      } else if (!old) b.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 260 })
    }
  }
  const copy = async (c, img) => {
    try {
      if (c.image) {
        const to = make('canvas')
        to.width = img.naturalWidth
        to.height = img.naturalHeight
        to.getContext('2d').drawImage(img, 0, 0)
        await navigator.clipboard.write([new ClipboardItem({ 'image/png': new Promise((done) => to.toBlob(done, 'image/png')) })])
      } else await navigator.clipboard.writeText(c.text)
      return true
    } catch { return false }
  }
  // It says so on the card itself, and nothing moves under the pointer.
  async function take(c, b) {
    const ok = await copy(c, b.querySelector('img')), time = b.querySelector('time')
    time.textContent = ok ? said.copied : said.failed
    b.classList.toggle('done', ok)
    if (ok) heard('bead', .45)
    tell(time.textContent)
    setTimeout(() => { time.textContent = clock(c.when); b.classList.remove('done') }, 1500)
  }
  // What is copied on this page goes in too, and never leaves it.
  const keep = (c, quiet) => {
    if (!c.image) {
      c.text = c.text.trim()
      if (!c.text) return
      const old = clips.findIndex((o) => o.text === c.text && !o.image)
      if (old >= 0) clips.splice(old, 1)
      c.code = /[{};]|^(brew|git|cd|npm) /m.test(c.text)
      c.icon = kind(c) === 'links' ? 'link' : c.code ? 'code' : 'text'
    }
    clips.push({ app: said.here, id: next++, when: Date.now(), ...c })
    fill()
    if (view === 'past') { P[0].h.v += 160; P[0].w.v += 90; s.wake() } else if (!quiet) say()
  }
  document.addEventListener('copy', (e) => {
    const from = e.target
    keep({ text: from instanceof HTMLInputElement ? from.value.slice(from.selectionStart, from.selectionEnd) : String(getSelection()) })
  })
  addEventListener('vlad-copy', (e) => keep({ text: e.detail }))
  const pick = (i) => {
    order[picked]?.classList.remove('picked')
    picked = clamp(i, -1, order.length - 1)
    order[picked]?.classList.add('picked')
    order[picked]?.scrollIntoView({ block: 'nearest' })
  }

  // ---- the filters, and the drop of glass that goes between them ----
  const pads = []
  let grip = null
  const aim = (b, touched) => {
    G.BAR_X.pull = G.BAR_W.pull = 210
    G.BAR_X.drag = G.BAR_W.drag = 21
    s.move(G.BAR_X, b.offsetLeft + b.offsetWidth / 2, 210, 21)
    s.move(G.BAR_W, b.offsetWidth, 210, 21)
    if (!touched || s.calm.matches) return
    s.move(G.LENS, 1, 420, 30)
    s.never(aim.off)
    if (!grip) aim.off = s.after(.3, () => s.move(G.LENS, 0, 190, 19))
  }
  const choose = (b) => {
    aim(b, true)
    if (filter === b.dataset.key) return
    filter = b.dataset.key
    for (const o of pads) o.setAttribute('aria-pressed', String(o === b))
    fill()
  }
  for (const [key, name] of said.filters) {
    const b = make('button', '', name)
    b.type = 'button'
    b.dataset.key = key
    b.setAttribute('aria-pressed', String(key === filter))
    b.addEventListener('click', (e) => { if (e.detail === 0) choose(b) })
    pads.push(b)
    tabs.append(b)
  }
  const under = (x) => pads.find((b) => x < b.offsetLeft + b.offsetWidth) ?? pads[pads.length - 1]
  tabs.addEventListener('pointerdown', (e) => {
    if (e.button) return
    const x = e.clientX - tabs.getBoundingClientRect().left
    grip = { id: e.pointerId, x, over: under(x) }
    tabs.setPointerCapture(e.pointerId)
    aim(grip.over, true)
  })
  tabs.addEventListener('pointermove', (e) => {
    if (!grip || e.pointerId !== grip.id) return
    const x = e.clientX - tabs.getBoundingClientRect().left
    if (Math.abs(x - grip.x) > 3) grip.pulled = true
    if (!grip.pulled) return
    grip.over = under(x)
    const half = grip.over.offsetWidth / 2
    s.move(G.BAR_X, clamp(x, 4 + half, tabs.offsetWidth - 4 - half), 900, 60)
    s.move(G.BAR_W, 2 * half, 210, 21)
    s.wake()
  })
  const ungrip = (e) => {
    if (!grip || e.pointerId !== grip.id) return
    const { over } = grip
    grip = null
    if (e.type === 'pointerup') choose(over)
    else aim(pads.find((b) => b.dataset.key === filter), true)
  }
  tabs.addEventListener('pointerup', ungrip)
  tabs.addEventListener('pointercancel', ungrip)

  // ---- the launcher ----
  let hits = [], first = 0
  const say_number = (v) => +v.toPrecision(12) + ''
  const search = () => {
    const typed = field.value.trim(), q = plain(typed), groups = []
    const deed = (d) => ({ ...d, says: said.kinds.command, key: said.run, found: q, run: d.run ? () => deeds[d.run]() : null })
    const all_deeds = said.deeds.map((d) => { const r = deed(d); r.run ??= away(r); return r })
    const files = only === 'files'
    field.placeholder = files ? said.seek : wide.w < 480 ? said.search : said.field
    const fits = (t) => plain(t).split(/\s+/).some((w) => w.startsWith(q)) || plain(t).includes(q)
    if (typed.startsWith(':')) return show_faces(q.slice(1).trim())
    if (files) {
      const some = said.things.filter((t) => (t.kind === 'file' || t.kind === 'folder') && fits(t.name)).map((t) => thing(t, q))
      groups.push([q ? '' : said.lately, some])
    } else if (!q) {
      groups.push([said.recent, said.things.filter((t) => t.kind === 'app').slice(0, 2).map((t) => thing(t, ''))])
      groups.push([said.commands, all_deeds])
    } else {
      const other = change(typed), v = other ? other[0] : sum(typed), site = /^(https?:\/\/)?[\w-]+(\.[\w-]+)*\.(com|org|net|io|dev|cl|es|app|ai|co|edu|gov|info|me|uk|de|fr)(\/\S*)?$/i.test(typed)
      if (v !== null) {
        const number = other ? +v.toPrecision(6) + '' : say_number(v), text = (said.lang === 'es' ? number.replace('.', ',') : number) + (other ? ' ' + other[1] : '')
        const r = { icon: 'sum', name: text, about: typed, says: other ? said.kinds.unit : said.kinds.sum, key: said.copy, big: true }
        r.run = async (b) => {
          const ok = await copy({ text })
          b.querySelector('em').textContent = ok ? said.copied : said.failed
          tell(ok ? said.copied : said.failed)
          if (ok) { heard('bead', .45); keep({ text, app: 'Vlad', icon: 'sum' }, true) }
        }
        groups.push(['', [r]])
      }
      if (site) { const r = { icon: 'web', name: said.visit.replace('%', typed), about: 'https://' + typed.replace(/^https?:\/\//, ''), says: said.kinds.site, key: said.open }; r.run = away(r); groups.push(['', [r]]) }
      const best = [...said.things.filter((t) => fits(t.name)).map((t) => thing(t, q)), ...all_deeds.filter((d) => fits(d.name))]
        .sort((x, y) => plain(y.name).startsWith(q) - plain(x.name).startsWith(q)).slice(0, 7)
      if (best.length) groups.push(['', best])
      const mine = clips.filter((c) => !c.image && plain(c.text).includes(q)).sort((x, y) => y.when - x.when).slice(0, 4).map((c) => {
        const r = { icon: c.icon ?? 'text', name: c.text.replace(/\s+/g, ' ').slice(0, 80), about: c.app + ' · ' + clock(c.when), says: said.kinds.copy, key: said.copy, found: q }
        r.run = async (b) => { const ok = await copy(c); b.querySelector('em').textContent = ok ? said.copied : said.failed; if (ok) heard('bead', .45); tell(ok ? said.copied : said.failed) }
        return r
      })
      if (mine.length) groups.push([said.copies, mine])
      const web = { icon: 'search', name: said.web.replace('%', typed), about: '', says: said.kinds.web, key: said.look }
      web.run = away(web)
      groups.push(['', [web]])
    }
    rows.replaceChildren()
    rows.scrollTop = 0
    hits = []
    for (const [title, some] of groups) {
      if (title) rows.append(make('h3', '', title))
      for (const r of some) {
        const b = line(r, hits.length)
        b.setAttribute('role', 'option')
        b.id = 'row' + hits.length
        b.tabIndex = -1
        if (r.big) b.classList.add('big')
        rows.append(b)
        hits.push([r, b])
      }
    }
    if (hits.length) mark(0)
    else {
      rows.append(make('p', 'none', said.none))
      field.removeAttribute('aria-activedescendant')
      foot.children[0].textContent = foot.children[1].textContent = ''
    }
  }
  // Signs by a word of theirs, in the language of the page.
  const show_faces = (q) => {
    const wall = make('div', 'faces')
    rows.replaceChildren(wall)
    rows.scrollTop = 0
    hits = []
    for (const [face, name] of said.faces.filter(([, name]) => plain(name).split(' ').some((w) => w.startsWith(q)))) {
      const b = make('button', '', face), r = { says: name, key: said.copy }
      b.type = 'button'
      b.id = 'row' + hits.length
      b.tabIndex = -1
      b.setAttribute('role', 'option')
      b.setAttribute('aria-label', name)
      r.run = async () => {
        const ok = await copy({ text: face })
        foot.children[0].textContent = ok ? said.copied : said.failed
        tell(foot.children[0].textContent)
        if (ok) { heard('bead', .45); keep({ text: face, app: 'Vlad' }, true) }
      }
      b.addEventListener('click', () => { mark(hits.findIndex((h) => h[1] === b)); r.run() })
      wall.append(b)
      hits.push([r, b])
    }
    if (hits.length) mark(0)
    else wall.replaceWith(make('p', 'none', said.none))
  }
  const mark = (i) => {
    if (!hits.length) return
    hits[first]?.[1].classList.remove('picked')
    hits[first]?.[1].setAttribute('aria-selected', 'false')
    first = (i + hits.length) % hits.length
    const [r, b] = hits[first]
    b.classList.add('picked')
    b.setAttribute('aria-selected', 'true')
    if (i) b.scrollIntoView({ block: 'nearest' })
    else rows.scrollTop = 0
    field.setAttribute('aria-activedescendant', b.id)
    foot.children[0].textContent = r.says
    foot.children[1].textContent = r.key
  }
  field.addEventListener('input', () => { quiet(); search(); field.value ? unfold() : s.after(.45, fold) })
  // What the page does by itself stops as soon as somebody takes over.
  let demo = []
  const quiet = () => { for (const t of demo) s.never(t); demo = []; fall_silent() }
  const type = () => {
    // The bar and its drops are seen first.
    let t = 2.3
    const put = (text) => { demo.push(s.after(t, () => { field.value = text; search(); if (text) unfold() })) }
    const [word, was] = [said.type, '127*24']
    for (let i = 1; i <= word.length; i++, t += .13) put(word.slice(0, i))
    t += 2.1
    for (let i = word.length - 1; i >= 0; i--, t += .07) put(word.slice(0, i))
    t += .3
    for (let i = 1; i <= was.length; i++, t += .1) put(was.slice(0, i))
  }

  // ---- where everything is ----
  const DROP = 42, BAR = 18, GAP = 13
  let view = null, docked = true, over = false, drag = null, tug = 0, saying = null, inBar = false, eager = null
  const pos = { x: 0, y: 0 }, big = { w: 640, h: 440 }, wide = { w: 600, h: 380 }
  const nothing = () => !view && docked && !caught_now
  const room = () => (s.step < 0 ? s.H * .6 : s.topOf(s.step)) - 14
  const size = () => {
    const w = Math.min(s.W - 20, clamp(s.W * .42, 640, 840)), was = columns
    big.w = Math.round(w)
    big.h = Math.round(clamp(room() - 2 * BAR - GAP - (s.pill ? 6 : 0), 190, 470))
    wide.w = Math.min(s.W - 20, 620)
    wide.h = Math.round(clamp(room() - s.notch.h - 34, 180, 408))
    columns = Math.max(2, Math.floor((w - 24) / 196))
    past.style.width = big.w + 'px'
    past.style.height = big.h + 'px'
    low = wide.w < 480 ? 23 : 28
    gap = wide.w < 480 ? 6 : 10
    dress()
    if (was !== columns) fill(true)
  }
  const shape = () => {
    if (view === 'find') {
      const y = Math.round((s.notch.h + room()) / 2), w = line_w() / 2
      return bare ? { x: s.cx - wide.w / 2 + w, y: y - wide.h / 2 + 6 + low, w, h: low, r: low, ink: .66 } : { x: s.cx, y, w: wide.w / 2, h: wide.h / 2, r: 26, ink: .66 }
    }
    if (docked) {
      const top = s.pill ? 6 : -40, low = (s.pill ? 6 : 0) + big.h + tug * .55
      return { x: s.cx, y: (top + low) / 2, w: big.w / 2 - tug * .06, h: (low - top) / 2, r: 32, ink: .66 }
    }
    const w = view ? big.w / 2 : DROP, h = view ? big.h / 2 : DROP
    if (!drag) {
      pos.x = clamp(pos.x, w + 10, Math.max(s.W - w - 10, w + 10))
      pos.y = clamp(pos.y, 12, Math.max(s.H - 2 * h - (view ? 66 : 14), 12))
    }
    return { x: pos.x, y: pos.y + h, w, h, r: view ? 32 : DROP, ink: view ? .66 : .1 }
  }
  // The bar of filters comes off the body, and goes with it.
  const bar = () => {
    const b = shape()
    return { x: b.x, y: b.y + b.h + GAP + BAR, w: tabs.offsetWidth / 2, h: BAR, r: BAR, ink: .9 }
  }
  const go = (pull = 150, damp = 19) => {
    const b = shape()
    s.piece(0, b, pull, damp)
    if (inBar) s.piece(1, bar(), pull, damp)
    const hung = docked && view === 'past' && !s.pill
    s.move(G.HANG, hung ? 1 : 0, 170, 26)
    s.move(G.EDGE, hung ? 30 : 12, 120, 20)
  }

  // ---- the bar and its drops ----
  // The launcher opens as a bar, and out of its end come three drops, each from the
  // one before it. The first letter drinks them, and then it is all of it. As
  // "strip.blood" in the app and "bud" in native/tour.m.
  let bare = false, out = false, only = '', low = 28, gap = 10, growing = false
  const line_w = () => wide.w - 3 * (2 * low + gap), DX = [G.DX0, G.DX1, G.DX2], DR = [G.DR0, G.DR1, G.DR2], orbs = []
  const dress = () => {
    find.classList.toggle('bare', bare)
    find.style.width = (bare ? line_w() : wide.w) + 'px'
    find.style.height = (bare ? 2 * low : wide.h) + 'px'
    field.setAttribute('aria-expanded', String(!bare))
  }
  const orb_at = (i) => { const b = shape(); return b.x + b.w + gap + low + i * (2 * low + gap) }
  const dry = () => { out = false; for (const o of DR) s.put(o, 0) }
  const bud = () => {
    const b = shape(), end = P[0].x.x + P[0].w.x
    out = true
    s.put(G.DY, P[0].y.x)
    s.move(G.DY, b.y, 105, 15.5)
    s.put(G.DJ, low)
    for (const i of [0, 1, 2]) {
      s.put(DX[i], end - low)
      s.put(DR[i], low * .82)
      s.move(DR[i], low, 120, 12)
      s.after(.085 * i, () => { if (out) for (let n = i; n < 3; n++) s.move(DX[n], orb_at(i), 190, 17) })
    }
    // Once apart they are drops, and nothing ties them.
    s.after(.34, () => { if (out) s.move(G.DJ, 8, 120, 20) })
  }
  const sip = (end) => {
    if (!out) return
    out = false
    s.move(G.DJ, low, 300, 34)
    for (const i of [0, 1, 2]) { s.move(DX[i], end - 2.4 * low, 300, 27); s.move(DR[i], low * .55, 260, 28) }
    s.after(.3, () => { if (!out) dry() })
  }
  const unfold = () => {
    if (view !== 'find' || !bare) return
    bare = false
    growing = true
    // What has the keys keeps them while it is not seen.
    if (find.contains(document.activeElement)) eager = find
    sip(s.cx + wide.w / 2)
    dress()
    s.piece(0, shape(), 210, 23)
    s.after(.5, () => { growing = false })
  }
  // With nothing typed it is a bar again.
  const fold = () => {
    if (view !== 'find' || bare || only || field.value) return
    bare = true
    growing = false
    dress()
    s.piece(0, shape(), 210, 25)
    s.after(.3, () => { if (view === 'find' && bare && !out) bud() })
  }
  const orb_does = [
    () => { field.value = ':'; search(); unfold(); field.focus({ preventScroll: true }) },
    () => { only = 'files'; search(); unfold(); field.focus({ preventScroll: true }) },
    () => open('past', true),
  ]
  for (const [i, name] of said.orbs.entries()) {
    const b = make('button', 'orb')
    b.type = 'button'
    b.innerHTML = [SIGNS.face, SIGNS.files, SIGNS.past][i]
    b.setAttribute('aria-label', name)
    b.title = name
    b.addEventListener('click', () => { quiet(); orb_does[i]() })
    const swell = (on) => { if (out) { s.move(DR[i], low + (on ? 3.5 : 0), 260, 17); s.wake() } }
    b.addEventListener('pointerenter', () => swell(true))
    b.addEventListener('pointerleave', () => swell(false))
    b.addEventListener('focus', () => swell(true))
    b.addEventListener('blur', () => swell(false))
    b.addEventListener('pointerdown', () => quiet())
    b.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowRight') orbs[Math.min(i + 1, 2)].focus()
      else if (e.key === 'ArrowLeft') (orbs[i - 1] ?? field).focus()
      else if (e.key === 'ArrowDown') { unfold(); field.focus({ preventScroll: true }) }
      // A letter goes where letters go.
      else if (e.key.length === 1 && e.key !== ' ' && !e.metaKey && !e.ctrlKey && !e.altKey) return field.focus({ preventScroll: true })
      else return
      e.preventDefault()
    })
    orbs.push(b)
    $('.orbs').append(b)
  }
  $('.orbs').setAttribute('aria-label', said.field)

  const mark_state = () => {
    knob.setAttribute('aria-expanded', String(!!view))
    knob.setAttribute('aria-label', said.start)
    isle.dataset.view = view ?? ''
    isle.classList.toggle('loose', !docked)
    loose.setAttribute('aria-label', docked ? said.float : said.dock)
    loose.innerHTML = docked ? SIGNS.float : SIGNS.dock
  }
  const open = (what, hand) => {
    quiet()
    if (view === what) return
    const was = view
    size()
    drop_catch()
    hush()
    view = what
    if (what === 'past') fill(true)
    else { field.value = only = ''; bare = true; growing = false; dress(); search() }
    if (was === 'find') sip(P[0].x.x + P[0].w.x)
    const v = s.isV
    if (v) s.merge()
    s.rest()
    s.colour(tint)
    s.move(G.NECK, 46 * s.g)
    heard('open', what === 'past' ? .32 : .25)
    s.warm(5)
    if (what === 'find') {
      if (was || !docked) go()
      else s.pour(0, shape())
      s.after(.4, () => { if (view === 'find' && bare && !out) bud() })
      s.move(G.HANG, 0)
      unbar()
    } else {
      if (docked) s.pour(0, shape())
      else go(140, 17)
      s.move(G.HANG, docked && !s.pill ? 1 : 0, 170, 26)
      s.move(G.EDGE, docked && !s.pill ? 30 : 12, 120, 20)
      if (v) s.piece(1, { ...shape(), w: 60, h: 30, r: 30 }, 105, 16)
      s.after(.42, () => {
        if (view !== 'past') return
        const b = shape()
        s.tuck(1)
        for (const [k, x] of Object.entries({ x: P[0].x.x, y: P[0].y.x + P[0].h.x - BAR, w: 90, h: BAR, r: BAR, ink: .9 })) s.put(P[1][k], x)
        s.appear(1)
        inBar = true
        s.bar = tabs.offsetWidth
        const now = pads.find((o) => o.dataset.key === filter)
        s.put(G.BAR_X, now.offsetLeft + now.offsetWidth / 2)
        s.put(G.BAR_W, now.offsetWidth)
        s.move(G.JOIN, 22, 300, 34)
        s.piece(1, { ...bar(), x: b.x }, 90, 13)
      })
    }
    s.appear(0)
    mark_state()
    // It takes the keys at once, before it is seen: nothing typed is lost.
    eager = hand ? (what === 'past' ? past : find) : null
    if (!hand) return
    eager.style.visibility = 'visible'
    ;(what === 'past' ? input : field).focus({ preventScroll: true })
  }
  const unbar = () => {
    inBar = false
    if (!s.there[1]) return
    s.piece(1, { x: P[0].x.to, y: P[0].y.to, w: 40, h: BAR, r: BAR, ink: .66 }, 130, 21)
    s.after(.4, () => { if (!inBar && !s.isV) s.tuck(1) })
  }
  const close = (still) => {
    quiet()
    if (!view) return
    const had = isle.contains(document.activeElement)
    const sips = out
    view = eager = null
    unbar()
    // The bar drinks its drops, and goes.
    sip(P[0].x.x + P[0].w.x)
    heard('close', .16)
    s.warm(4)
    s.move(G.HANG, 0, 120, 22)
    s.move(G.EDGE, 12, 120, 20)
    if (docked) s.after(sips ? .1 : 0, () => { if (!view) s.drain(0) })
    else { pos.x = P[0].x.to; pos.y = P[0].y.to - P[0].h.to; go(130, 16) }
    mark_state()
    if (had) { follow(); knob.focus({ preventScroll: true }) }
    if (!still) rest_v()
  }
  // The V comes back where there is nothing else to see.
  const rest_v = () => s.after(.8, () => { if (nothing() && !s.isV && (s.step === 0 || s.step === HOME) && s.shown) { s.tuck(0); s.tuck(1); s.vee() } })
  const land = () => {
    docked = true
    tug = 0
    if (view) go(150, 17)
    else { s.drain(0); s.colour(tint); rest_v() }
    if (view !== 'find') s.after(.1, () => s.rest())
    mark_state()
    s.warm(4)
  }
  const leave = (x, y) => {
    fall_silent()
    if (s.isV) { s.merge(); s.drain(1) }
    docked = false
    tug = 0
    pos.x = x
    pos.y = y
    s.appear(0)
    s.rest()
    go(view ? 150 : 210, view ? 17 : 18)
    mark_state()
    s.warm(5)
  }

  // ---- what the notch says ----
  const hush = () => { s.never(saying); saying = null; glance.dataset.on = '' }
  // The last copy: its icon, one line and when.
  const say = (stays = 2.4) => {
    if (view || !docked || caught_now || !s.shown) return
    const c = newest(), ago = Date.now() - c.when
    glance.replaceChildren(sign(c.icon ?? 'text'), make('b', '', c.image ? c.text : c.text.replace(/\s+/g, ' ')), make('span', '', ago < 6e4 ? said.now : ago < 36e5 ? said.min.replace('%', Math.floor(ago / 6e4)) : clock(c.when)))
    glance.dataset.on = '1'
    s.out = true
    s.never(saying)
    const w = Math.min(s.pill ? 150 : s.notch.w + 84, s.W / 2 - 14)
    s.swell(w, s.pill ? 44 : s.notch.h + 38, s.pill ? 19 : 20)
    glance.style.width = 2 * w + 'px'
    saying = s.after(stays, () => { if (over) return say(1); hush(); if (!near) s.out = false; s.rest() })
  }
  // Under the pointer it swells at once, and if it stays, it says the last copy.
  let near = false, wait = null
  const enter = () => {
    over = true
    if (view || !docked || caught_now || saying) return
    if (!s.pill) s.swell(s.notch.w + 9, s.notch.h + 9, 15, 240, 15)
    wait = s.after(.3, () => { if (over) say(1) })
  }
  const exit = () => {
    over = false
    s.never(wait)
    if (view || !docked || caught_now) return
    if (!saying) s.rest()
  }
  // The pill comes out when the pointer goes up to it, and hides once it leaves.
  root.addEventListener('pointermove', (e) => {
    if (!s.pill || e.pointerType === 'touch') return
    const r = s.stage.getBoundingClientRect(), close_by = e.clientY - r.top < 46 && Math.abs(e.clientX - r.left - s.cx) < 170
    if (close_by === near) return
    near = close_by
    s.never(near ? hide : null)
    if (near) { s.out = true; if (nothing() && !saying) s.rest() } else hide = s.after(.45, () => { if (!near && !saying && !over) { s.out = false; if (nothing()) s.rest() } })
  }, { passive: true })
  let hide = null

  // ---- the voice ----
  // Dictation: a drop that speaks shakes the water, and its words come up under it.
  // The voice is made up, a word after the other: this page never asks for a
  // microphone. As "tour_voice" in native/tour_tools.h.
  const FORCE = [.95, .5, .85, .45, .8, .5, 1, .55, .75, .6, .9, .7]
  const [bars, said_] = ['.isle > .bars', '.said'].map((q) => root.querySelector(q))
  let talk = null
  const uttered = (t) => {
    const words = said.speech.split(' ')
    let at = .35
    for (const [n, word] of words.entries()) {
      const lasts = .13 + .052 * word.length, beats = Math.max(1, Math.round(word.length / 2.8)), k = (t - at) / lasts, so_far = words.slice(0, n).join(' ')
      if (k < 0) return [0, so_far]
      if (k < 1) return [FORCE[n % 12] * (.35 + .65 * Math.abs(Math.sin(k * beats * Math.PI))) * Math.min(1, Math.sin(k * Math.PI) * 2.4), so_far]
      at += lasts + (word.endsWith(',') ? .42 : .06)
    }
    return [t < at + .5 ? 0 : -1, said.speech]
  }
  const mouth = () => {
    const top = s.notch.h + 48, low = room() - 78, r = clamp((low - top) * .24, 28, 58)
    return { x: s.cx, y: Math.round(top + (low - top) * .5), r }
  }
  const speak = () => {
    if (!docked || caught_now) return
    if (s.isV) { s.merge(); s.drain(1) }
    hush()
    const { x, y, r } = mouth()
    talk = { t: 0, times: 0, words: null }
    s.colour(tint)
    s.move(G.HANG, 0)
    s.pour(0, { x, y, w: r, h: r, r, ink: .7 })
    s.warm(3)
    // The notch says it too, as when one dictates.
    demo.push(s.after(.55, () => {
      const w = Math.min(s.pill ? 150 : s.notch.w + 96, s.W / 2 - 14)
      const small = bars.cloneNode(true)
      small.style.cssText = '' // not where the big ones stand
      glance.replaceChildren(small, make('b'))
      glance.dataset.on = '1'
      saying = {}
      s.out = true
      s.swell(w, s.pill ? 44 : s.notch.h + 38, 20)
      glance.style.width = 2 * w + 'px'
      talk.on = true
    }))
  }
  const fall_silent = () => {
    if (!talk) return
    const said_it = talk.on
    talk = null
    if (!said_it) return
    hush()
    s.out = false
    s.rest()
  }
  // Each picture: how loud it is, and what has been said.
  const utter = (dt) => {
    const at = talk && mouth(), b = P[0]
    let loud = 0
    if (talk?.on) {
      let words = said.speech
      if (s.calm.matches) loud = .6
      else if (talk.times < 2) {
        [loud, words] = uttered(talk.t += dt)
        if (loud < 0) loud = 0
        // Again after a while, and then it rests with the words there.
        if (talk.t > 9.5) { talk.t = 0; talk.times++ }
      }
      if (words !== talk.words) {
        talk.words = said_.textContent = words
        glance.querySelector('b').textContent = words.length > 34 ? '…' + words.slice(words.indexOf(' ', words.length - 34) + 1) : words || said.listening
      }
    }
    const now = s.hum(dt, talk?.on && talk.times < 2 ? at : null, loud), seen = s.calm.matches && talk ? loud : now
    if (talk) {
      for (const el of root.querySelectorAll('.bars')) el.style.setProperty('--loud', seen.toFixed(2))
      if (talk.on && !s.calm.matches) for (const k of ['w', 'h', 'r']) s.move(b[k], at.r * (1 + .18 * now), 420, 26)
    }
    place(bars, b.x.x - 22, b.y.x - 23, talk ? smooth(1 - Math.abs(b.w.x - at.r) / 26) : 0)
    place(said_, s.cx - said_.offsetWidth / 2, at ? at.y + at.r * 1.18 + 16 : 0, talk ? 1 : 0)
  }

  // ---- pictures of the screen ----
  const C = s.more(['X', 'Y', 'W', 'H', 'R', 'SEEN', 'FLASH'])
  let caught_now = null, picking = null
  const still_picture = caught.querySelector('img')
  const surround = (x, y, w, h) => {
    const f = picking.frame
    f.hidden = w < 2 || h < 2
    f.style.cssText = `left:${x}px;top:${y}px;width:${w}px;height:${h}px`
    f.firstChild.textContent = Math.round(w) + ' × ' + Math.round(h)
  }
  const unpick = () => { if (picking) { picking.veil.remove(); picking = null } }
  const ask = (byhand) => {
    unpick()
    close(true)
    drop_catch()
    const veil = make('div', 'pick'), frame = make('div', 'frame')
    frame.append(make('span'))
    frame.hidden = true
    veil.append(frame)
    isle.append(veil)
    picking = { veil, frame }
    if (!byhand) return
    veil.classList.add('byhand')
    veil.append(make('p', '', said.drag))
    tell(said.drag)
    let from = null
    const where = (e) => { const r = veil.getBoundingClientRect(); return [clamp(e.clientX - r.left, 0, r.width), clamp(e.clientY - r.top, 0, r.height)] }
    const rect = (e) => { const [x, y] = where(e); return [Math.min(x, from[0]), Math.min(y, from[1]), Math.abs(x - from[0]), Math.abs(y - from[1])] }
    veil.addEventListener('pointerdown', (e) => { if (e.button) return unpick(); from = where(e); veil.setPointerCapture(e.pointerId); veil.classList.add('busy') })
    veil.addEventListener('pointermove', (e) => { if (from) surround(...rect(e)) })
    veil.addEventListener('pointerup', (e) => {
      if (!from) return
      const r = rect(e)
      from = null
      unpick()
      if (r[2] > 7 && r[3] > 7) shoot(...r)
      else if (nothing()) rest_v()
    })
    veil.addEventListener('pointercancel', unpick)
    veil.addEventListener('contextmenu', (e) => { e.preventDefault(); unpick() })
  }
  // As with the crosshair: from one corner to the other.
  const show_how = () => {
    ask(false)
    const w = Math.min(344 * s.g, s.W * .5), h = Math.min(214 * s.g, (room() - 60) * .62), x = Math.round(clamp(s.W * .76 - w / 2, 12, s.W - w - 12)), y = Math.round(s.notch.h + 34)
    const from = performance.now(), lasts = s.calm.matches ? 1 : 850, mine = picking
    const next_ = (now) => {
      if (picking !== mine) return
      const k = clamp((now - from) / lasts, 0, 1)
      surround(x, y, Math.round(w * smooth(k)), Math.round(h * smooth(k)))
      if (k < 1) return requestAnimationFrame(next_)
      demo.push(s.after(.2, () => { if (picking !== mine) return; unpick(); shoot(x, y, Math.round(w), Math.round(h)) }))
    }
    requestAnimationFrame(next_)
  }
  // Taken, it flies to the notch, whose black comes out to meet it and holds it.
  const shoot = async (x, y, w, h) => {
    heard('glass', .4)
    const from = s.snap(), to = make('canvas'), k = Math.min(2, 1400 / w)
    to.width = Math.round(w * k)
    to.height = Math.round(h * k)
    const on = to.getContext('2d')
    if (from) on.drawImage(from, x / s.W * from.width, y / s.H * from.height, w / s.W * from.width, h / s.H * from.height, 0, 0, to.width, to.height)
    else {
      const g = on.createLinearGradient(0, 0, 0, to.height)
      g.addColorStop(0, '#a80d10')
      g.addColorStop(1, '#4d0305')
      on.fillStyle = g
      on.fillRect(0, 0, to.width, to.height)
    }
    const image = await new Promise((done) => to.toBlob((b) => done(URL.createObjectURL(b)), 'image/jpeg', .9))
    still_picture.src = image
    still_picture.alt = said.shot
    try { await still_picture.decode() } catch {}
    const fit = Math.min(1, 216 / w, 132 / h, (s.W - 60) / w), rest = { w: Math.max(44, Math.round(w * fit)), h: Math.max(44, Math.round(h * fit)) }
    const down = s.pill ? 15 : s.notch.h + 7
    caught_now = { rest, down, phase: 'lift' }
    for (const [o, v] of [[C.X, x + w / 2], [C.Y, y + h / 2], [C.W, w / 2], [C.H, h / 2], [C.R, 2], [C.SEEN, 1], [C.FLASH, .75]]) s.put(o, v)
    s.move(C.FLASH, 0, 260, 34)
    caught.hidden = false
    caught.classList.remove('rests')
    s.warm(5)
    s.move(C.R, 14, 200, 26)
    s.move(C.W, w / 2 * .965, 260, 20)
    s.move(C.H, h / 2 * .965, 260, 20)
    const mine = caught_now
    keep({ image, text: said.shot, app: said.shot, icon: 'camera' }, true)
    tell(said.shot + '. ' + said.copied)
    s.after(.17, () => {
      if (caught_now !== mine) return
      // Sideways first and then up, so that it comes in from below.
      mine.phase = 'fly'
      if (s.isV) { s.merge(); s.drain(0); s.drain(1) }
      s.move(C.X, s.cx, 105, 19)
      s.move(C.Y, down + rest.h / 2, 62, 14.2)
      s.move(C.W, rest.w / 2, 115, 19.5)
      s.move(C.H, rest.h / 2, 115, 19.5)
      s.move(C.R, 12, 120, 22)
      if (s.calm.matches) hold()
    })
  }
  const hold = () => {
    const { rest, down } = caught_now
    caught_now.phase = 'rests'
    s.out = true
    s.swell(rest.w / 2 + 9 + (s.pill ? 0 : 0), down + rest.h + 9, 21, 190, 17)
    s.move(G.NOTCH_W, Math.max(rest.w / 2 + 9, s.pill ? 0 : s.notch.w + 10), 190, 17)
    s.move(C.X, s.cx, 170, 22)
    s.move(C.Y, down + rest.h / 2, 190, 17)
    s.move(C.W, rest.w / 2, 190, 21)
    s.move(C.H, rest.h / 2, 190, 21)
    caught.classList.add('rests')
    stay(6)
  }
  const stay = (seconds) => { const mine = caught_now; s.never(mine.off); mine.off = s.after(s.calm.matches ? 0 : seconds, () => { if (caught_now === mine && !s.calm.matches) let_go() }) }
  // Into the notch.
  const let_go = () => {
    if (!caught_now || caught_now.phase === 'in') return
    const mine = caught_now
    s.never(mine.off)
    mine.phase = 'in'
    caught.classList.remove('rests')
    s.out = near
    s.rest()
    s.move(C.Y, s.pill ? -20 : s.notch.h * .4, 150, 24)
    s.move(C.W, mine.rest.w * .17, 170, 25)
    s.move(C.H, mine.rest.h * .12, 170, 25)
    s.move(C.SEEN, 0, 150, 24)
    s.after(.5, () => { if (caught_now === mine) { drop_catch(); rest_v() } })
  }
  const drop_catch = () => {
    if (!caught_now) return
    s.never(caught_now.off)
    caught_now = null
    caught.hidden = true
    s.rest()
  }
  caught.querySelector('button').addEventListener('click', (e) => { e.stopPropagation(); let_go() })
  still_picture.addEventListener('click', () => open('past'))
  caught.addEventListener('pointerenter', () => { if (caught_now?.phase === 'rests') s.never(caught_now.off) })
  caught.addEventListener('pointerleave', () => { if (caught_now?.phase === 'rests') stay(2) })
  still_picture.addEventListener('dragend', (e) => { if (e.dataTransfer.dropEffect !== 'none') let_go() })

  // ---- what follows the glass ----
  const place = (el, x, y, seen) => {
    // Unseen, it stays where it was: it could make the page wider.
    if (seen > .02) el.style.transform = `translate(${Math.round(x)}px,${Math.round(y)}px)`
    el.style.opacity = seen
    el.style.visibility = seen > .02 || el === eager ? 'visible' : 'hidden'
  }
  // It is seen inside its glass, and only there.
  const fits = (n, w, h) => {
    const o = P[n], in_ = Math.min(o.w.x * 2 / w, o.h.x * 2 / h)
    return smooth((in_ - .93) / .055) * (drag || tug ? 1 : smooth(1.4 - (Math.hypot(o.x.to - o.x.x, o.y.to - o.y.x) + 2 * Math.max(0, Math.abs(o.h.to - o.h.x) - 8)) / 22))
  }
  function follow(dt) {
    const b = P[0]
    utter(dt ?? 0)
    if (C && picking === null && caught_now) {
      if (caught_now.phase === 'fly') {
        const far = C.Y.x - C.H.x - s.notch.h
        if (far < 230 && !caught_now.met) {
          caught_now.met = true
          s.out = true
          s.swell(s.pill ? 64 : 86, s.pill ? 46 : s.notch.h + 24, 22, 150, 15)
        }
        if (far < 74 && Math.abs(C.X.x - s.cx) < 60) hold()
      }
      const w = Math.max(4, C.W.x * 2), h = Math.max(4, C.H.x * 2)
      caught.style.cssText = `width:${w}px;height:${h}px;transform:translate(${C.X.x - w / 2}px,${C.Y.x - h / 2}px);border-radius:${Math.max(2, C.R.x)}px;opacity:${clamp(C.SEEN.x, 0, 1)};--flash:${clamp(C.FLASH.x, 0, 1)}`
    }
    const hung = docked && !s.pill, full = hung ? big.h + 40 : big.h
    place(past, b.x.x - big.w / 2, hung ? 0 : b.y.x - b.h.x, view === 'past' && s.there[0] ? fits(0, big.w - tug * .12, full) : 0)
    if (view === 'find' && growing && !s.calm.matches) {
      // What is typed stays where it is, and the rest shows as far as the glass goes.
      place(find, b.x.x - b.w.x, b.y.x - b.h.x, 1)
      find.style.clipPath = `inset(0 ${Math.max(0, wide.w - 2 * b.w.x)}px ${Math.max(0, wide.h - 2 * b.h.x)}px 0)`
    } else {
      const [w, h] = bare ? [line_w(), 2 * low] : [wide.w, wide.h]
      if (view === 'find') find.style.clipPath = ''
      place(find, b.x.x - w / 2, b.y.x - b.h.x, view === 'find' && s.there[0] ? fits(0, w, h) : 0)
    }
    for (const [i, el] of orbs.entries()) {
      el.style.width = el.style.height = 2 * low + 'px'
      place(el, DX[i].x - low, G.DY.x - low, out ? smooth((DR[i].x / low - .9) / .08) * smooth(1.4 - Math.abs(DX[i].to - DX[i].x) / 16) : 0)
    }
    place(tabs, P[1].x.x - tabs.offsetWidth / 2, P[1].y.x - BAR, view === 'past' && inBar ? fits(1, tabs.offsetWidth, 2 * BAR) : 0)
    const gw = glance.offsetWidth
    place(glance, s.cx - gw / 2, G.NOTCH_H.x - 38, glance.dataset.on && gw ? smooth((G.NOTCH_W.x * 2 / gw - .93) / .055) : 0)
    // The button is over the notch, or over the drop.
    const loose_ = !docked || (drag && s.there[0] && !view)
    const w = loose_ ? 2 * DROP : Math.max(2 * G.NOTCH_W.x, s.pill ? 160 : 0), h = loose_ ? 2 * DROP : Math.max(G.NOTCH_H.x, 44)
    knob.style.width = w + 'px'
    knob.style.height = h + 'px'
    knob.style.transform = `translate(${(loose_ ? b.x.x : s.cx) - w / 2}px,${loose_ ? b.y.x - DROP : 0}px)`
    knob.style.visibility = view || caught_now || !s.shown ? 'hidden' : 'visible'
    knob.firstChild.style.opacity = !docked && !view ? smooth(1 - Math.abs(b.w.x - DROP) / 16) : 0
    // Over the words, they are bent by the glass, and the real ones step aside.
    const over_ = (n) => { const p = P[n], z = s.words().firstElementChild.getBoundingClientRect(), r = s.stage.getBoundingClientRect(); return s.there[n] && p.y.x + p.h.x + 16 > z.top - r.top && p.x.x + p.w.x + 16 > z.left - r.left && p.x.x - p.w.x - 16 < z.right - r.left && p.y.x - p.h.x - 16 < z.bottom - r.top }
    if (s.shown && !docked) s.under(over_(0) || over_(1))
    else if (s.shown && covered) s.under(false)
    covered = !docked
  }
  let covered = false
  s.follow = follow
  s.busy = () => !!drag || !!grip
  s.closed = () => !!view || !!caught_now
  // The pill is not seen while the history is in its place.
  s.taken = () => view === 'past' && docked

  // ---- the hand ----
  const point = (e) => { const r = s.stage.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top] }
  const hold_it = (e) => {
    if (e.button || e.target.closest('.head button, input, label')) return
    const [x, y] = point(e), b = P[0]
    drag = { id: e.pointerId, x, y, gx: x - b.x.x, gy: y - (b.y.x - b.h.x), moved: false, from: e.currentTarget, trail: [[x, y, e.timeStamp]] }
    e.currentTarget.setPointerCapture(e.pointerId)
  }
  const drag_it = (e) => {
    if (!drag || e.pointerId !== drag.id) return
    const [x, y] = point(e)
    if (!drag.moved && Math.hypot(x - drag.x, y - drag.y) < 5) return
    if (!drag.moved) { hush(); s.never(wait) }
    drag.moved = true
    drag.trail.push([x, y, e.timeStamp])
    if (drag.trail.length > 6) drag.trail.shift()
    if (docked) {
      // It resists, like gum, until it lets go.
      const pulled = Math.max(y - drag.y, 0)
      if (view) {
        tug = pulled * .8
        go(420, 32)
        if (tug > 100 || Math.abs(x - drag.x) > 150) leave(x - drag.gx, y - Math.min(drag.gy, 60))
        if (!docked) drag.gy = Math.min(drag.gy, 60)
      } else {
        if (s.isV) { s.merge(); s.drain(1); s.tuck(0) }
        s.appear(0)
        s.piece(0, { x: s.cx + (x - s.cx) * .5, y: Math.min(y * .7, 74), w: 30, h: 32, r: 30, ink: .1 }, 420, 32)
        s.move(G.NECK, 60 * s.g)
        if (pulled > 84 || Math.abs(x - drag.x) > 150) { drag.gx = 0; drag.gy = DROP; leave(x, y - DROP) }
      }
    } else {
      pos.x = x - drag.gx
      pos.y = y - drag.gy
      const b = shape()
      s.piece(0, b, 240, 20)
      s.move(P[0].x, b.x, 1500, 74)
      s.move(P[0].y, b.y, 1500, 74)
      if (inBar) { s.piece(1, bar(), 420, 30) }
    }
    s.warm(4)
  }
  const drop_it = (e) => {
    if (!drag || e.pointerId !== drag.id) return
    const { moved, trail, from } = drag
    drag = null
    tug = 0
    if (moved && !docked) {
      const p = trail[0], q = trail[trail.length - 1], t = Math.max(q[2] - p[2], 8)
      if (e.timeStamp - q[2] < 60) { pos.x += (q[0] - p[0]) / t * 110; pos.y += (q[1] - p[1]) / t * 110 }
      // Thrown at the notch, it melts in again.
      if (Math.min(pos.y, P[0].y.x - P[0].h.x) < 46 && Math.abs(pos.x - s.cx) < big.w * .42) land()
      else go(190, 19)
    } else if (moved && view) go()
    else if (moved) { s.drain(0); rest_v() } else if (from === knob && e.type === 'pointerup') open('past')
    s.warm(4)
  }
  for (const el of [knob, head]) {
    el.addEventListener('pointerdown', hold_it)
    el.addEventListener('pointermove', drag_it)
    el.addEventListener('pointerup', drop_it)
    el.addEventListener('pointercancel', drop_it)
  }
  // Keys and assistive tools click without a pointer.
  knob.addEventListener('click', (e) => { if (e.detail === 0) open('past', true) })
  knob.addEventListener('pointerenter', (e) => { if (e.pointerType !== 'touch') enter() })
  knob.addEventListener('pointerleave', exit)
  for (const el of [past, find, tabs]) el.addEventListener('pointerdown', quiet)
  $('.shut').addEventListener('click', () => close())
  $('.shoot').addEventListener('click', () => ask(true))
  loose.addEventListener('click', () => (docked ? leave(s.cx, 74) : land()))
  input.addEventListener('input', () => fill())
  find.querySelector('.foot').addEventListener('click', () => hits[first]?.[1].click())

  // ---- the keyboard ----
  past.addEventListener('keydown', (e) => {
    if (e.target.closest('.head button')) return
    const typed = e.target === input && input.value, many = filter === 'mac' ? 1 : columns
    if (e.key === 'ArrowDown') pick(picked < 0 ? 0 : Math.min(picked + many, order.length - 1))
    else if (e.key === 'ArrowUp') pick(picked - many)
    else if (e.key === 'ArrowRight' && !typed) pick(picked + 1)
    else if (e.key === 'ArrowLeft' && !typed) pick(picked - 1)
    else if (e.key === 'Enter' && e.target === input) (order[picked] ?? order[0])?.click()
    else return
    e.preventDefault()
  })
  find.addEventListener('keydown', (e) => {
    const wall = rows.querySelector('.faces'), many = wall ? getComputedStyle(wall).gridTemplateColumns.split(' ').length : 1
    if (bare) {
      if (e.key === 'ArrowRight' && !field.value && out) orbs[0].focus()
      else if (e.key === 'ArrowDown' || e.key === 'Enter') unfold()
      else return
    } else if (e.key === 'ArrowDown') mark(first + many)
    else if (e.key === 'ArrowUp') mark(first - many)
    else if (wall && e.key === 'ArrowRight') mark(first + 1)
    else if (wall && e.key === 'ArrowLeft') mark(first - 1)
    else if (e.key === 'Enter') hits[first]?.[1].click()
    else return
    quiet()
    e.preventDefault()
  })
  const seen = () => { const r = s.stage.getBoundingClientRect(); return r.bottom > innerHeight * .5 }
  const MODS = { Control: 'control', Alt: 'option', Meta: 'command', Shift: 'shift' }
  const caps = (on, key) => { for (const el of root.querySelectorAll('.on .key[data-mod="' + MODS[key] + '"]')) el.classList.toggle('lit', on) }
  addEventListener('keydown', (e) => {
    if (MODS[e.key]) return caps(true, e.key)
    if (e.key === 'Escape') {
      if (picking) { unpick(); rest_v() } else if (view && (isle.contains(document.activeElement) || document.activeElement === document.body)) {
        const box = view === 'past' ? input : field
        if (box.value || (view === 'find' && only)) { box.value = only = ''; view === 'past' ? fill() : (search(), fold()) } else close()
      }
      return
    }
    if (!seen()) return
    if (e.ctrlKey && e.altKey && e.code === 'KeyV') press('past', true)
    else if (e.ctrlKey && e.altKey && e.code === 'KeyS') press('shoot', true)
    else if (e.ctrlKey && e.altKey && e.code === 'KeyM') press('dictate', true)
    else if (e.altKey && !e.ctrlKey && !e.metaKey && e.code === 'Space') press('find', true)
    else return
    e.preventDefault()
  })
  addEventListener('keyup', (e) => { if (MODS[e.key]) caps(false, e.key) })
  addEventListener('blur', () => { for (const k of Object.keys(MODS)) caps(false, k) })

  // ---- the steps ----
  const light = (what) => {
    for (const el of root.querySelectorAll(`.keys-of[data-do="${what}"] .key`)) {
      el.classList.add('lit')
      setTimeout(() => el.classList.remove('lit'), 500)
    }
  }
  const press = (what, hand) => {
    const spoke = !!talk
    quiet()
    if (!s.shown) s.go(Math.max(s.step, 0), true)
    light(what)
    if (what === 'shoot') hand ? ask(true) : show_how()
    // Pressed again, it ends: and the drop goes back up.
    else if (what === 'dictate') {
      if (view) close(true)
      if (spoke) s.drain(0)
      else speak()
      if (hand && !spoke) tell(said.speech)
    }
    else if (view === what) close()
    else open(what, hand)
  }
  const deeds = { past: () => open('past', true), area: () => ask(true), circle: () => { close(); dispatchEvent(new Event('vlad-circle')) } }
  // What is pulled out of the island and let go over the water began in it.
  let began = false
  root.addEventListener('pointerdown', (e) => { began = isle.contains(e.target) }, true)
  root.addEventListener('click', (e) => {
    const b = e.target.closest('.keys-of')
    if (b) press(b.dataset.do, e.detail === 0 || matchMedia('(hover: hover)').matches)
    // A press on the water closes it, as one outside of Vlad does.
    else if (view && !began && !isle.contains(e.target) && !e.target.closest('a, button')) close()
  })
  let tint = RED
  const linear = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255)
  for (const b of root.querySelectorAll('[data-tint]')) b.addEventListener('click', () => {
    for (const o of root.querySelectorAll('[data-tint]')) o.setAttribute('aria-pressed', String(o === b))
    tint = b.dataset.tint === '#d90d21' ? RED : linear(b.dataset.tint)
    if (view) s.colour(tint)
    else open('past')
    s.wake()
  })
  for (const b of root.querySelectorAll('[data-shape]')) b.addEventListener('click', () => {
    for (const o of root.querySelectorAll('[data-shape]')) o.setAttribute('aria-pressed', String(o === b))
    const pill = b.dataset.shape === 'pill'
    if (pill === s.pill) return
    if (view) close()
    s.after(view ? .6 : 0, () => {
      s.pill = pill
      s.out = pill
      s.rest()
      // It shows where it is, says the last copy, and hides.
      if (pill) s.after(.5, () => say(1.8))
    })
  })
  s.onstep = (step, was) => {
    quiet()
    unpick()
    if (step === was) { mark_state(); return arrive(step) }
    if (caught_now) let_go()
    if (!docked) { docked = true; if (view) s.drain(0) }
    if (view) close(true)
    else if (s.there[0] && !s.isV) s.drain(0)
    mark_state()
    arrive(step)
  }
  // Each step is tried by itself, a moment after, if nobody does before.
  const arrive = (step) => {
    size()
    if (step === 0 || step === HOME) {
      if (!s.isV) rest_v()
      if (step === HOME) for (const t of [2, 4.6, 7.2]) demo.push(s.after(t, beat))
      return
    }
    if (s.isV) { s.merge(); s.drain(0); s.drain(1) }
    demo.push(s.after(1.05, () => {
      const what = ['', 'past', 'find', 'shoot', 'dictate'][step]
      if (view === what) return
      press(what)
      if (what === 'find') type()
    }))
  }
  // Up here: the notch swells now and then.
  const beat = () => {
    if (s.step !== HOME || !nothing() || over || saying || s.pill || s.calm.matches) return
    s.swell(s.notch.w + 20, s.notch.h + 15, 18, 150, 13)
    heard('heart', .7)
    s.after(.42, () => { if (nothing() && !over && !saying) s.rest() })
  }
  s.onsize = () => { size(); if (talk) { const { x, y, r } = mouth(); s.piece(0, { x, y, w: r, h: r, r, ink: .7 }) } if (view || !docked) { go(); if (docked && !view) s.drain(0) }
    if (out) { s.move(G.DY, shape().y); for (const i of [0, 1, 2]) { s.move(DX[i], orb_at(i)); s.move(DR[i], low) } } }

  size()
  fill(true)
  mark_state()
  return { open, close, ask, state: () => ({ view, docked, clips: clips.length, caught: caught_now?.phase ?? null, filter, demo: demo.length }) }
}

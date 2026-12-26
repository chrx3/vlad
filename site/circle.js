// Circle to search, on a page that can be drawn on. As in the app: what has its
// middle inside the loop is taken, a click takes a line and a drag along some
// lines takes those. Without this, the picture of it is seen.
const figure = document.querySelector('.ring')
const said = JSON.parse(document.querySelector('.ring-words').textContent)
const section = figure.closest('section')
const calm = matchMedia('(prefers-reduced-motion: reduce)')
if (matchMedia('(hover: none)').matches) said.hint = said.tap

const svg = (inner) => `<svg viewBox="0 0 16 16" aria-hidden="true">${inner}</svg>`
const ICONS = {
  open: svg('<circle cx="8" cy="8" r="6"/><path d="m10.500 5.500-1.600 3.400-3.400 1.600 1.600-3.400z"/>'),
  copy: svg('<rect x="5.500" y="2" width="8" height="9.500" rx="1.800"/><path d="M10.500 13.800H4.300A1.800 1.800 0 0 1 2.500 12V5"/>'),
  search: svg('<circle cx="7" cy="7" r="4.500"/><path d="m10.500 10.500 3.500 3.500"/>'),
  translate: svg('<path d="M1.800 4h7M5.300 2.300V4M7.300 4c-.6 2.700-2.500 4.600-5 5.500M3.500 6.200c.8 1.500 2 2.600 3.600 3.300M7.800 13.800l3-7 3 7M8.800 11.500h4"/>'),
  image: svg('<rect x="2" y="3" width="12" height="10" rx="1.800"/><path d="m2.500 11.500 3.500-3.500 2.500 2.500 2-2 3 3"/><circle class="full" cx="10.700" cy="6" r=".9"/>'),
}
const make = (tag, name, text) => {
  const el = document.createElement(tag)
  if (name) el.className = name
  if (text !== undefined) el.textContent = text
  return el
}

// ---- the page, and what is over it ----
const paper = make('div', 'paper'), words = []
for (const [i, text] of said.page.entries()) {
  const p = make('p', i ? '' : 'name')
  for (const one of text.split(' ')) {
    const w = make('span', '', one)
    if (p.firstChild) p.append(' ')
    p.append(w)
    words.push({ el: w, text: one, block: i })
  }
  paper.append(p)
}
const scene = make('img', 'scene')
scene.alt = ''
scene.src = said.root + 'media/land-3.webp'
scene.draggable = false
paper.append(scene)
const ink = document.createElementNS('http://www.w3.org/2000/svg', 'svg')
ink.setAttribute('aria-hidden', 'true')
ink.innerHTML = '<path class="dim" fill-rule="evenodd"/><g></g><path class="edge"/><path class="line"/>'
const [dim, bars, edge, line] = ink.children
const hint = make('p', 'hint'), card = make('div', 'found'), told = make('p', 'told')
card.setAttribute('role', 'group')
card.setAttribute('aria-label', said.name)
card.tabIndex = -1
card.inert = true
told.setAttribute('role', 'status')
figure.replaceChildren(paper, ink, hint, card, told)
figure.classList.add('works')
for (const el of section.querySelectorAll('[hidden]')) el.hidden = false

const box = () => ({ w: figure.clientWidth, h: figure.clientHeight })
const measure = () => {
  const at = figure.getBoundingClientRect()
  let row = -1, last = null
  for (const w of words) {
    const r = w.el.getBoundingClientRect()
    w.x = r.left - at.left, w.y = r.top - at.top, w.w = r.width, w.h = r.height
    if (!last || last.block !== w.block || Math.abs(last.y - w.y) > w.h / 2) row++
    w.row = row
    last = w
  }
}
const around = (list, pad) => {
  const x = Math.min(...list.map((o) => o.x)) - pad, y = Math.min(...list.map((o) => o.y)) - pad
  return { x, y, w: Math.max(...list.map((o) => o.x + (o.w ?? 0))) + pad - x, h: Math.max(...list.map((o) => o.y + (o.h ?? 0))) + pad - y }
}

// ---- the line that is drawn ----
const mid = (a, b) => `${((a.x + b.x) / 2).toFixed(1)} ${((a.y + b.y) / 2).toFixed(1)}`
const trail = (p, closed) => {
  if (p.length < 2) return ''
  let d = 'M' + (closed ? mid(p.at(-1), p[0]) : `${p[0].x} ${p[0].y}`)
  for (let i = 0; i < p.length - (closed ? 0 : 1); i++) d += `Q${p[i].x.toFixed(1)} ${p[i].y.toFixed(1)} ${mid(p[i], p[(i + 1) % p.length])}`
  return d + (closed ? 'Z' : `L${p.at(-1).x} ${p.at(-1).y}`)
}
const plate = (r) => `M${r.x} ${r.y}h${r.w}v${r.h}h${-r.w}z`
const paint = (d, hole = d) => {
  const { w, h } = box()
  ink.setAttribute('viewBox', `0 0 ${w} ${h}`)
  dim.setAttribute('d', plate({ x: 0, y: 0, w, h }) + hole)
  edge.setAttribute('d', d)
  line.setAttribute('d', d)
}
const inside = (p, x, y) => {
  let turns = 0
  for (let i = 0; i < p.length; i++) {
    const a = p[i], b = p[(i + 1) % p.length]
    const side = (b.x - a.x) * (y - a.y) - (x - a.x) * (b.y - a.y)
    if (a.y <= y ? b.y > y && side > 0 : b.y <= y && side < 0) turns += a.y <= y ? 1 : -1
  }
  return turns !== 0
}
// Next to nothing along a line of text, whichever way it goes.
const thick = (p) => {
  const n = p.length, x = p.reduce((s, o) => s + o.x, 0) / n, y = p.reduce((s, o) => s + o.y, 0) / n
  let xx = 0, xy = 0, yy = 0
  for (const o of p) xx += (o.x - x) ** 2, xy += (o.x - x) * (o.y - y), yy += (o.y - y) ** 2
  const way = Math.atan2(2 * xy, xx - yy) / 2
  const across = p.map((o) => (o.y - y) * Math.cos(way) - (o.x - x) * Math.sin(way))
  return Math.max(...across) - Math.min(...across)
}

// ---- what came of it ----
let state = 'rest', before = 'rest', points = [], turn = 0, touched = false, taken = null
const say_hint = (text) => { hint.textContent = text }
const rest = (text = said.hint) => {
  turn++
  if (card.contains(document.activeElement)) section.querySelector('.keys-of').focus({ preventScroll: true })
  state = figure.dataset.state = 'rest'
  card.inert = true
  taken = null
  say_hint(text)
  if (text !== said.hint) {
    const now = turn
    told.textContent = text
    setTimeout(() => { if (now === turn) say_hint(said.hint) }, 2600)
  }
}
const lines_of = (list) => {
  const rows = new Map()
  for (const w of list) rows.set(w.row, [...(rows.get(w.row) ?? []), w])
  return [...rows.values()]
}
const text_of = (list) => list.reduce((all, w, i) => all + (i ? (list[i - 1].block === w.block ? ' ' : '\n') : '') + w.text, '')
const link_in = (text) => text.match(/(?:https?:\/\/)?(?:[\w-]+\.)+[a-z]{2,}(?:\/\S*)?/i)?.[0]

const button = (what, cap, label, run) => {
  const b = make(typeof run === 'string' ? 'a' : 'button', 'do')
  b.innerHTML = ICONS[what]
  const [first, more] = label.split('|'), full = () => { const n = make('span', '', first); if (more) n.append(make('s', '', more)); return n }
  b.append(full(), make('kbd', '', cap))
  b.dataset.key = cap
  b.lastChild.setAttribute('aria-hidden', 'true')
  if (typeof run === 'string') { b.href = run; b.target = '_blank'; b.rel = 'noopener' } else {
    b.type = 'button'
    b.addEventListener('click', async () => {
      let done = said.copied
      try { await run() } catch { done = said.failed }
      b.querySelector('span').textContent = told.textContent = done
      setTimeout(() => b.querySelector('span').replaceWith(full()), 1500)
    })
  }
  return b
}
const copy_text = async (text) => {
  await navigator.clipboard.writeText(text)
  dispatchEvent(new CustomEvent('vlad-copy', { detail: text }))
}
// The page as it is, without what was drawn on it.
const cut = async (r) => {
  await scene.decode()
  const { w, h } = box(), k = Math.min(devicePixelRatio || 1, 3)
  const x = Math.max(r.x, 0), y = Math.max(r.y, 0)
  const c = make('canvas')
  c.width = Math.round((Math.min(r.x + r.w, w) - x) * k)
  c.height = Math.round((Math.min(r.y + r.h, h) - y) * k)
  const g = c.getContext('2d')
  g.setTransform(k, 0, 0, k, -x * k, -y * k)
  g.fillStyle = getComputedStyle(paper).backgroundColor
  g.fillRect(0, 0, w, h)
  const at = scene.offsetTop, tall = scene.offsetHeight, grow = Math.max(w / scene.naturalWidth, tall / scene.naturalHeight)
  const sw = w / grow, sh = tall / grow
  g.drawImage(scene, (scene.naturalWidth - sw) / 2, (scene.naturalHeight - sh) * .12, sw, sh, 0, at, w, tall)
  g.textBaseline = 'alphabetic'
  for (const o of words) {
    const look = getComputedStyle(o.el)
    g.font = `${look.fontWeight} ${look.fontSize} ${look.fontFamily}`
    g.letterSpacing = look.letterSpacing === 'normal' ? '0px' : look.letterSpacing
    g.fillStyle = look.color
    const m = g.measureText(o.text)
    g.fillText(o.text, o.x, o.y + (o.h + m.fontBoundingBoxAscent - m.fontBoundingBoxDescent) / 2)
  }
  return new Promise((ok, no) => c.toBlob((b) => (b ? ok(b) : no(new Error('no picture'))), 'image/png'))
}
const copy_image = (r) => navigator.clipboard.write([new ClipboardItem({ 'image/png': cut(r) })])

const show = (list, region, hand) => {
  const text = text_of(list), link = link_in(text)
  taken = { text, region }
  bars.innerHTML = lines_of(list).map((row) => {
    const r = around(row, 0)
    return `<rect x="${r.x - 3}" y="${r.y}" width="${r.w + 6}" height="${r.h}" rx="4"/>`
  }).join('')
  const ask = encodeURIComponent(text), dos = make('div', 'dos')
  if (link) {
    const b = button('open', 'O', said.open, /^https?:/i.test(link) ? link : 'https://' + link)
    b.querySelector('span').append(' ', make('i', '', link.replace(/^https?:\/\//i, '').split('/')[0]))
    dos.append(b)
  }
  if (text) dos.append(
    button('copy', '⏎', said.copy, () => copy_text(text)),
    button('search', 'S', said.search, 'https://www.google.com/search?q=' + ask),
    button('translate', 'T', said.translate, `https://translate.google.com/?sl=auto&tl=${said.into}&op=translate&text=${ask}`))
  dos.append(button('image', 'I', said.image, () => copy_image(region)))
  dos.firstChild.classList.add('leads')
  card.replaceChildren(make('p', '', text || said.nothing), dos)
  told.textContent = text || said.nothing

  // Under it if it fits, over it if not, and never outside of the page.
  const { w, h } = box(), wide = card.offsetWidth, tall = card.offsetHeight, gap = 12
  const under = region.y + region.h + gap, over = region.y - gap - tall
  const y = under + tall <= h - 8 || over < 8 ? Math.min(under, h - 8 - tall) : over
  const x = Math.min(Math.max(region.x + region.w / 2 - wide / 2, 8), w - wide - 8)
  card.style.left = x + 'px'
  card.style.top = Math.max(y, 8) + 'px'
  card.style.transformOrigin = `50% ${y === over ? '100%' : '0'}`
  card.inert = false
  state = figure.dataset.state = 'found'
  if (hand) dos.firstChild.focus({ preventScroll: true })
}
const begin = () => {
  turn++
  before = state
  measure()
  points = []
  bars.textContent = ''
  card.inert = true
  paint('')
  state = figure.dataset.state = 'draw'
}
const finish = (hand) => {
  const all = around(points, 0), long = points.reduce((s, p, i) => s + (i ? Math.hypot(p.x - points[i - 1].x, p.y - points[i - 1].y) : 0), 0)
  const a = points[0], z = points.at(-1)
  if (Math.hypot(all.w, all.h) < 6 || Math.hypot(z.x - a.x, z.y - a.y) > .9 * long || thick(points) < 8) {
    const rows = new Set(words.filter((w) => points.some((p) => p.x > w.x - 8 && p.x < w.x + w.w + 8 && p.y > w.y - 2 && p.y < w.y + w.h + 2)).map((w) => w.row))
    const list = words.filter((w) => rows.has(w.row))
    // A press elsewhere is also how the card is put away.
    if (!list.length) return rest(before === 'found' ? said.hint : said.none)
    const r = around(list, 6)
    paint('', plate(r))
    return show(list, r, hand)
  }
  paint(trail(points, true))
  show(words.filter((w) => inside(points, w.x + w.w / 2, w.y + w.h / 2)), around(points, 5), hand)
}

// ---- by hand ----
let pressed = null
const spot = (e) => { const r = figure.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top } }
figure.addEventListener('pointerdown', (e) => {
  if (e.button || pressed !== null || card.contains(e.target)) return
  touched = true
  pressed = e.pointerId
  figure.setPointerCapture(pressed)
  begin()
  points.push(spot(e))
})
figure.addEventListener('pointermove', (e) => {
  if (e.pointerId !== pressed) return
  const all = e.getCoalescedEvents?.() ?? []
  for (const one of all.length ? all : [e]) {
    const p = spot(one), last = points.at(-1)
    if (Math.hypot(p.x - last.x, p.y - last.y) >= 3) points.push(p)
  }
  paint(trail(points))
})
figure.addEventListener('pointerup', (e) => {
  if (e.pointerId !== pressed) return
  pressed = null
  finish(true)
})
// The finger was going down the page, and not around something.
figure.addEventListener('pointercancel', (e) => {
  if (e.pointerId !== pressed) return
  pressed = null
  rest()
})

// ---- by itself ----
const loop_around = (r) => {
  const cx = r.x + r.w / 2, cy = r.y + r.h / 2, rx = r.w / 2 + 17, ry = r.h / 2 + 10, p = []
  const bend = (v) => Math.sign(v) * Math.abs(v) ** .72
  for (let i = 0; i <= 96; i++) {
    const a = -2.5 + i / 96 * 6.55, out = 1 + .035 * Math.sin(2 * a + 1) + .05 * i / 96
    p.push({ x: cx + rx * bend(Math.cos(a)) * (1 + (out - 1) / 3), y: cy + ry * bend(Math.sin(a)) * out })
  }
  return p
}
const play = (hand) => {
  touched = true
  begin()
  const now = turn, all = loop_around(around(words.filter((w) => w.block === 0), 0))
  if (calm.matches) { points = all; return finish(hand) }
  let from = null
  const step = (t) => {
    if (now !== turn) return
    from ??= t + 180
    const k = Math.min(Math.max((t - from) / 1100, 0), 1), eased = k < .5 ? 2 * k * k : 1 - (2 - 2 * k) ** 2 / 2
    points = all.slice(0, Math.max(Math.ceil(eased * all.length), 1))
    paint(trail(points))
    k < 1 ? requestAnimationFrame(step) : finish(hand)
  }
  requestAnimationFrame(step)
}
const keys = section.querySelector('.keys-of')
const press = (hand) => {
  for (const el of keys.children) el.classList.add('lit')
  setTimeout(() => { for (const el of keys.children) el.classList.remove('lit') }, 500)
  // On a narrow page the button is under the picture.
  const r = figure.getBoundingClientRect()
  if (r.top < 0 || r.bottom > innerHeight) figure.scrollIntoView({ block: 'center' })
  play(hand)
}
keys.addEventListener('click', (e) => press(e.detail === 0))
addEventListener('vlad-circle', () => press(true))

const in_sight = () => { const r = figure.getBoundingClientRect(); return r.bottom > innerHeight * .25 && r.top < innerHeight * .75 }
addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && state !== 'rest' && in_sight()) { pressed = null; return rest() }
  if (e.ctrlKey && e.altKey && e.code === 'KeyF' && in_sight()) { e.preventDefault(); return press(true) }
  if (e.ctrlKey || e.metaKey || e.altKey || !card.contains(document.activeElement)) return
  if (e.key === 'Enter' && document.activeElement !== card) return
  const b = card.querySelector(`[data-key="${e.key === 'Enter' ? '⏎' : CSS.escape(e.key.toUpperCase())}"]`)
  if (b) { e.preventDefault(); b.click() }
})
new IntersectionObserver(([e], me) => {
  if (touched) return me.disconnect()
  if (e.intersectionRatio >= .6) { me.disconnect(); play() }
}, { threshold: .6 }).observe(figure)
let width = figure.clientWidth
new ResizeObserver(() => {
  if (figure.clientWidth === width) return
  width = figure.clientWidth
  if (state !== 'rest') { pressed = null; rest() }
}).observe(figure)
rest()

// For looking at it from outside: it changes nothing.
window.vlad_circle = { state: () => ({ state, text: taken?.text ?? null, hint: hint.textContent }), cut: () => cut(taken.region) }

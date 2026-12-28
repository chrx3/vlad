// Read the screen, on a page of its own. As in the app: a light goes down it and
// its words are marked, they are selected as on any page, and a card comes beside
// what is selected. A drag from an empty spot takes an area. Without this, the
// picture of it is seen.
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
    const w = make('span', /^(?:https?:\/\/)?(?:[\w-]+\.)+[a-z]{2,}(?:\/\S*)?$/i.test(one) ? 'link' : '', one)
    // The space is one of its own, to be marked between two that are.
    if (p.firstChild) p.append(make('span', 'gap', ' '))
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
const light = make('div', 'light'), area = make('div', 'area'), hint = make('p', 'hint'), card = make('div', 'found'), told = make('p', 'told')
light.setAttribute('aria-hidden', 'true')
area.setAttribute('aria-hidden', 'true')
card.setAttribute('role', 'group')
card.setAttribute('aria-label', said.name)
card.tabIndex = -1
card.inert = true
told.setAttribute('role', 'status')
figure.replaceChildren(paper, light, area, hint, card, told)
figure.classList.add('works')
for (const el of section.querySelectorAll('[hidden]')) el.hidden = false

const box = () => ({ w: figure.clientWidth, h: figure.clientHeight })
const measure = () => {
  const at = figure.getBoundingClientRect()
  for (const w of words) {
    const r = w.el.getBoundingClientRect()
    w.x = r.left - at.left, w.y = r.top - at.top, w.w = r.width, w.h = r.height
  }
}
const around = (list, pad) => {
  const x = Math.min(...list.map((o) => o.x)) - pad, y = Math.min(...list.map((o) => o.y)) - pad
  return { x, y, w: Math.max(...list.map((o) => o.x + (o.w ?? 0))) + pad - x, h: Math.max(...list.map((o) => o.y + (o.h ?? 0))) + pad - y }
}

// ---- what came of it ----
let state = 'rest', turn = 0, touched = false, taken = null
const rest = (close) => {
  turn++
  if (card.contains(document.activeElement)) section.querySelector('.keys-of').focus({ preventScroll: true })
  state = figure.dataset.state = 'rest'
  card.inert = true
  taken = null
  for (const w of words) w.el.classList.remove('on', ...(close ? ['read'] : []))
  area.hidden = true
  light.hidden = true
  hint.textContent = said.hint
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

const show = (list, region, hand, piece) => {
  const text = text_of(list), link = link_in(text)
  taken = { text, region }
  for (const w of words) w.el.classList.toggle('on', list.includes(w))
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
  // The picture of a piece of it, only of an area that was dragged.
  if (piece) dos.append(button('image', 'I', said.image, () => copy_image(region)))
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

// ---- by hand ----
// The words the browser has selected, whole.
const selected = () => {
  const s = getSelection()
  if (!s.rangeCount || s.isCollapsed) return []
  const r = s.getRangeAt(0)
  return words.filter((w) => {
    const node = w.el.firstChild
    return r.intersectsNode(node) && !(r.endContainer === node && !r.endOffset) && !(r.startContainer === node && r.startOffset === node.length)
  })
}
const take = (hand) => {
  const list = selected()
  if (!list.length) return
  measure()
  show(list, around(list, 4), hand)
}
let pressed = null, from = null, later = 0
const spot = (e) => { const r = figure.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top } }
const dragged = (e) => {
  const p = spot(e)
  return { x: Math.min(from.x, p.x), y: Math.min(from.y, p.y), w: Math.abs(p.x - from.x), h: Math.abs(p.y - from.y) }
}
figure.addEventListener('pointerdown', (e) => {
  if (e.button || pressed !== null || card.contains(e.target)) return
  touched = true
  rest()
  // Over a word, or with a finger, the browser selects as on any page.
  if (e.pointerType === 'touch' || e.target.matches('.gap') || words.some((w) => w.el === e.target)) { pressed = 'text'; return }
  e.preventDefault()
  getSelection().removeAllRanges()
  pressed = 'area'
  from = spot(e)
  figure.setPointerCapture(e.pointerId)
})
figure.addEventListener('pointermove', (e) => {
  if (pressed !== 'area') return
  const r = dragged(e)
  area.hidden = false
  Object.assign(area.style, { left: r.x + 'px', top: r.y + 'px', width: r.w + 'px', height: r.h + 'px' })
})
addEventListener('pointerup', (e) => {
  const was = pressed
  pressed = null
  if (was === 'area') {
    const r = dragged(e)
    if (r.w < 6 && r.h < 6) return rest()
    measure()
    return show(words.filter((w) => w.x + w.w / 2 > r.x && w.x + w.w / 2 < r.x + r.w && w.y + w.h / 2 > r.y && w.y + w.h / 2 < r.y + r.h), r, true, true)
  }
  if (was !== 'text') return
  const link = words.find((w) => w.el === e.target && w.el.matches('.link'))
  // What a press selects is there once it is over.
  setTimeout(() => {
    if (selected().length) return take(true)
    if (!link) return
    measure()
    show([link], around([link], 4), true)
  })
})
// The finger was going down the page.
figure.addEventListener('pointercancel', () => { pressed = null; rest() })
// With the handles of a phone, or with the keyboard.
document.addEventListener('selectionchange', () => {
  clearTimeout(later)
  if (pressed === 'area' || !paper.contains(getSelection().anchorNode)) return
  later = setTimeout(() => take(false), 350)
})
// A press on the card leaves the selection as it is.
card.addEventListener('mousedown', (e) => e.preventDefault())

// ---- by itself ----
const play = (hand) => {
  touched = true
  rest(true)
  getSelection().removeAllRanges()
  measure()
  const now = turn, title = words.filter((w) => w.block === 0)
  const done = () => show(title, around(title, 4), hand)
  if (calm.matches) {
    for (const w of words) w.el.classList.add('read')
    return done()
  }
  state = figure.dataset.state = 'draw'
  light.hidden = false
  let began = null
  const step = (t) => {
    if (now !== turn) return
    began ??= t + 120
    const passed = t - began, y = Math.max(passed / 800, 0) * (box().h + 80)
    light.style.translate = `0 ${y}px`
    for (const w of words) if (w.y + w.h / 2 < y) w.el.classList.add('read')
    // Then the name is dragged over.
    const many = Math.floor((passed - 900) / 220) + 1
    title.forEach((w, i) => w.el.classList.toggle('on', i < many))
    if (many <= title.length) return requestAnimationFrame(step)
    light.hidden = true
    done()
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
  if (e.key === 'Escape' && in_sight()) { pressed = null; getSelection().removeAllRanges(); return rest(true) }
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

// The stage of the page: clear water, the drop of ink that falls into it from the
// notch, and the glass that floats in front. Everything moves with the springs and
// the times of the welcome tour (native/tour.m); ink.js paints it.
import { LOOK, pour } from './ink.js'

export const clamp = (v, a, b) => Math.min(Math.max(v, a), b)
export const smooth = (k) => { k = clamp(k, 0, 1); return k * k * (3 - 2 * k) }
export const RED = [.857, .052, .091]
const spring = (x) => ({ x, v: 0, to: x, pull: 120, drag: 20 })
// Where the water is still clear at each step, from the top, and how deep the ink
// looks: every step dyes a little more.
const POOLS = [.555, .49, .30, .17, -.06, -.3], LATES = [0, .12, .36, .55, .8, 1]
// How often the level of a voice is taken, and how many are still in the water.
const BEAT = .12, LEVELS = 15
// Without the graphics card for it, the page is painted from the start and the
// glass is plain: the same pieces, drawn by the browser.
function plain(stage) {
  const add = (name) => { const el = document.createElement('i'); el.className = name; stage.append(el); return el }
  const pool = add('pool'), bodies = [add('body'), add('body'), add('body')], drops = [add('body'), add('body'), add('body')], vee = add('vee'), pad = add('pad'), notch = add('hole')
  // The V of the icon, as in tools/icon.m.
  vee.innerHTML = '<svg viewBox="202 262 620 510"><path d="M492 526 456 436 430 512 316 330 202 262 443.5 705.3A78 78 0 0 0 580.5 705.3L822 262 708 330 594 512 568 436 532 526Z"/><path d="M512 540C523 583 552 626 559.5 646.9A52 52 0 1 1 464.5 646.9C472 626 501 583 512 540Z"/></svg>'
  const put = (el, x, y, w, h, r, cos = 1, sin = 0) => {
    el.style.cssText = `width:${2 * w}px;height:${2 * h}px;border-radius:${Math.min(r, w, h)}px;transform:translate(${x - w}px,${y - h}px) matrix(${cos},${sin},${-sin},${cos},0,0)`
  }
  return {
    plain: true, level: 0, size() {}, due: () => true, hear() {}, words() {}, soak() {},
    draw(a) {
      pool.style.transform = `translateY(${a[23]}px)`
      bodies.forEach((el, i) => {
        const b = 24 + 8 * i, m = 48 + 4 * i
        put(el, a[b], a[b + 1], a[b + 2], a[b + 3], a[b + 4], a[m + 2], a[m + 3])
        el.hidden = !a[b + 6]
        el.style.opacity = i < 2 ? 1 - a[11] : 1
        el.style.setProperty('--dark', a[b + 7])
        el.style.setProperty('--hung', i ? 0 : a[4])
        el.style.setProperty('--tint', `rgb(${[100, 101, 102].map((k) => Math.round(a[k] * 255))})`)
      })
      drops.forEach((el, i) => {
        const r = a[128 + i]
        put(el, a[124 + i], a[127], r, r, r)
        el.hidden = r < 1
        el.style.setProperty('--dark', a[31])
        el.style.setProperty('--hung', 0)
        el.style.setProperty('--tint', `rgb(${[100, 101, 102].map((k) => Math.round(a[k] * 255))})`)
      })
      put(vee, a[20], a[21] + 4 * a[28] / 93, a[28] / .3, a[28] * 255 / 93, 0)
      vee.style.opacity = a[11]
      put(pad, a[96], a[97], a[98], a[99], a[99])
      pad.hidden = a[98] < 1
      put(notch, a[12], a[16], a[13], a[14], a[15])
    },
  }
}

// "heard" is told the name and the loudness of what sounds.
export async function open(root, heard) {
  const calm = matchMedia('(prefers-reduced-motion: reduce)')
  const stage = root.querySelector('.stage')
  let canvas, ink
  const give_up = () => {
    canvas.remove()
    ink = plain(stage)
    root.classList.add('plain')
    const falls = !s.shown
    s.settled()
    // The drop may be on its way: it is taken as fallen.
    if (falls) { s.rest(); tuck(0); s.vee(true); s.go(s.step, true) }
    wake()
  }
  const paint = async () => {
    canvas = document.createElement('canvas')
    canvas.setAttribute('aria-hidden', 'true')
    try { ink = await pour(canvas) } catch (why) { console.warn('Vlad: ' + why.message); ink = null }
    if (ink) stage.prepend(canvas)
    else ink = plain(stage)
    root.classList.toggle('plain', !!ink.plain)
    if (ink.plain) return
    canvas.addEventListener('webglcontextlost', (e) => {
      e.preventDefault()
      const was = canvas
      give_up()
      // It comes back painted: nobody waits for the drop twice.
      was.addEventListener('webglcontextrestored', async () => {
        for (const el of [...stage.querySelectorAll('i')]) el.remove()
        await paint()
        written = ''
        measure(true)
      }, { once: true })
    })
  }
  await paint()

  const s = { root, stage, calm, W: 0, H: 0, cx: 0, g: 1, mid: 0, notch: { w: 92, h: 32, r: 10 }, pill: false, step: -1, shown: false, tint: RED }
  const G = s.G = Object.fromEntries(['POOL', 'TOP', 'LATE', 'JOIN', 'NECK', 'CROSS', 'NOTCH_W', 'NOTCH_T', 'NOTCH_H', 'NOTCH_R', 'BLACK', 'HANG', 'EDGE', 'DRINK', 'BAR_X', 'BAR_W', 'LENS', 'RED', 'GREEN', 'BLUE', 'DX0', 'DX1', 'DX2', 'DY', 'DR0', 'DR1', 'DR2', 'DJ'].map((n) => [n, spring(0)]))
  const P = s.P = [0, 1, 2].map(() => Object.fromEntries(['x', 'y', 'w', 'h', 'r', 't', 'ink'].map((n) => [n, spring(0)])))
  const all = [...Object.values(G), ...P.flatMap((o) => Object.values(o))]
  // More of what moves, for others: it takes the same steps.
  s.more = (names) => Object.fromEntries(names.map((n) => { const o = spring(0); all.push(o); return [n, o] }))
  const there = s.there = [false, false, false], jets = [0, 1, 2].map(() => ({ until: -1 }))
  let drinks = null, clock = 0, time = 0, hit = -1, timers = [], falling = null, rate = 0, warmth = 0
  const hand = { x: -999, y: -999, wx: -999, wy: -999 }

  // ---- moving ----
  const put = s.put = (o, x) => { o.x = o.to = x; o.v = 0 }
  const move = s.move = (o, to, pull = 150, drag = 20) => { o.to = to; o.pull = pull; o.drag = drag; if (calm.matches) put(o, to) }
  const piece = s.piece = (n, { x, y, w, h, r, t = 0, ink = 0 }, pull, drag) => { for (const [k, v] of Object.entries({ x, y, w, h, r, t, ink })) move(P[n][k], v, pull, drag) }
  const after = s.after = (seconds, what) => { const t = { at: clock + (calm.matches ? 0 : seconds), what }; timers.push(t); wake(); return t }
  s.never = (t) => { timers = timers.filter((o) => o !== t) }
  // Inside the notch, where it is not seen.
  const nest = () => (s.pill ? { x: s.cx, y: (G.NOTCH_T.x + G.NOTCH_H.x) / 2, w: 50, h: 11, r: 11 } : { x: s.cx, y: 0, w: s.notch.w * .7, h: s.notch.h * .72, r: 9 })
  const leaving = [null, null, null]
  const tuck = s.tuck = (n) => { for (const [k, v] of Object.entries({ t: 0, ink: 0, ...nest() })) put(P[n][k], v); there[n] = false; leaving[n] = null }
  const show = s.appear = (n) => { if (!there[n]) tuck(n); s.never(leaving[n]); leaving[n] = null; there[n] = true }
  // Back into the notch, and gone once in it.
  s.drain = (n) => {
    if (!there[n] || leaving[n]) return
    piece(n, { ...nest(), r: 40 * s.g }, 120, 22)
    leaving[n] = after(.62, () => tuck(n))
  }
  // First down and then wide, as something poured.
  s.pour = (n, to) => { show(n); piece(n, to, 105, 15.5); move(P[n].w, to.w, 74, 13) }

  // ---- the ink ----
  const jet = (n, x, y, r, ink, vx, vy, seconds) => { if (!calm.matches) jets[n] = { x, y, r, ink, vx, vy, until: clock + seconds } }
  s.drip = (always) => {
    if (calm.matches || !s.shown || (!always && s.closed?.())) return
    const { g, cx } = s, low = s.pill ? 0 : s.notch.h, side = (s.step % 2 ? 1 : -1) * g
    if (!s.pill) {
      move(G.NOTCH_H, low + 12 * g, 240, 15)
      move(G.NOTCH_R, 16 * g)
    }
    after(.16, () => {
      s.rest()
      jet(0, cx + side * 6, low + 14 * g, 12 * g, 13, side * 34, 460 * g, .62)
      jet(1, cx - side * 17, low + 10 * g, 8 * g, 12, -side * 26, 300 * g, 1)
      heard('drip', .36)
      s.warm(7)
    })
    after(.52, () => { heard('bead', .2); jet(2, cx + side * 27, low + 8 * g, 7 * g, 12, side * 12, 250 * g, .9) })
  }
  // For how long yet the water moves: then it stops, little by little.
  s.warm = (seconds) => { warmth = Math.max(warmth, clock + seconds); wake() }

  // ---- a voice in the water ----
  // Told where it speaks from and how loud it is now, its waves go out; told
  // nothing, the last ones leave. As "hum" in native/tour.m.
  const voice = { x: 0, y: 0, wave: 0, beat: 0, loud: 0, levels: new Array(LEVELS).fill(0), on: false }
  s.hum = (dt, at, loud = 0) => {
    voice.loud += (loud - voice.loud) * Math.min(1, dt * (loud > voice.loud ? 24 : 11))
    if (at) { voice.x = at.x; voice.y = at.y; voice.on = true }
    if (!voice.on || calm.matches) return voice.loud
    voice.wave = (voice.wave + 5.2 * dt / BEAT) % (2 * Math.PI)
    for (voice.beat += dt; voice.beat >= BEAT; voice.beat -= BEAT) { voice.levels.pop(); voice.levels.unshift(voice.loud) }
    if (at || Math.max(...voice.levels) > .004) s.warm(1)
    else { voice.on = false; voice.levels.fill(0) }
    return voice.loud
  }

  // ---- the notch ----
  // As it is when nothing happens. A pill hides whole, past the edge.
  s.rest = () => {
    const [w, t, h, r, black] = s.pill ? (s.taken?.() ? [70, -150, -120, 15, 200] : s.out ? [70, 6, 36, 15, 200] : [70, -36, -6, 15, 200]) : [s.notch.w, -s.notch.h, s.notch.h, s.notch.r, s.notch.h]
    for (const [o, v] of [[G.NOTCH_W, w], [G.NOTCH_T, t], [G.NOTCH_H, h], [G.NOTCH_R, r], [G.BLACK, black]]) move(o, v)
  }
  // It comes out: so wide, and down to there.
  s.swell = (w, low, r, pull = 230, drag = 19) => {
    move(G.NOTCH_W, w, pull, drag)
    move(G.NOTCH_T, s.pill ? 6 : -low, pull, drag)
    move(G.NOTCH_H, low, pull, drag)
    move(G.NOTCH_R, r, pull, drag)
    move(G.BLACK, s.pill ? low - 24 : Math.max(s.notch.h, low - 40), pull, drag)
  }

  // ---- the V of the icon ----
  // Two pieces that cross, and open into its wings.
  s.vee = (born) => {
    const k = .40 * s.g * s.fit, half = Math.hypot(196, 390) / 2 * k, wide = 93 * k, turn = Math.atan2(196, 390)
    for (const i of [0, 1]) {
      if (born) { show(i); for (const [n, v] of Object.entries({ x: s.cx, y: s.mid, w: 4, h: 4, r: 4, t: 0, ink: 0 })) put(P[i][n], v) }
      show(i)
      piece(i, { x: s.cx + (i ? 98 : -98) * k, y: s.mid, w: wide, h: half + wide, r: wide, t: i ? turn : -turn }, 90, 14)
    }
    move(G.HANG, 0)
    move(G.NECK, 46 * s.g)
    move(G.JOIN, 10 * s.g)
    move(G.CROSS, 1, 40, 13)
    s.colour(RED)
    s.isV = true
  }
  s.merge = () => {
    s.isV = false
    move(G.CROSS, 0, 220, 30)
    move(G.JOIN, 0, 220, 30)
  }
  s.colour = (c) => [G.RED, G.GREEN, G.BLUE].forEach((o, i) => move(o, c[i], 90, 19))

  // ---- the drop ----
  const begin = () => {
    const { g, cx, notch } = s, top = Math.max(s.H * .17, notch.h + 96 * g)
    hit = -1
    put(G.NECK, 46 * g)
    // Clear water comes up, to under the notch.
    after(.10, () => move(G.TOP, top, 13, 6))
    // Ink swells out of the notch, hangs from it and lets go.
    after(.75, () => {
      move(G.NOTCH_W, notch.w + 18 * g, 60, 12)
      move(G.NOTCH_H, notch.h + 14 * g, 60, 12)
      move(G.NOTCH_R, 20 * g)
      tuck(0)
      show(0)
      move(G.NECK, 52 * g, 80, 18)
      piece(0, { x: cx, y: notch.h + 34 * g, w: 23 * g, h: 27 * g, r: 23 * g, ink: .35 }, 38, 10)
    })
    // From here on the ink may go over what is written, which goes from dark to white.
    after(1.05, () => words(true))
    after(1.42, () => {
      s.rest()
      move(G.NECK, 20 * g, 120, 20)
      // Falling: longer than wide, and faster and faster.
      piece(0, { x: cx, y: top + 40 * g, w: 20 * g, h: 32 * g, r: 20 * g, ink: .35 }, 95, 5)
      falling = top
    })
  }
  // It touches the water, and there it is a drop no more.
  const splash = (top) => {
    const { g, cx } = s
    falling = null
    tuck(0)
    hit = clock
    heard('wake', .8)
    heard('drop', .5)
    heard('song', 1)
    move(G.NECK, 46 * g, 60, 16)
    jet(0, cx - 4 * g, top + 18 * g, 17 * g, 14, -34 * g, 560 * g, .75)
    // What was left hanging goes after it.
    after(.10, () => jet(1, cx + 36 * g, top + 14 * g, 11 * g, 12, 30 * g, 420 * g, 1.1))
    after(.34, () => jet(2, cx - 32 * g, top + 10 * g, 8 * g, 12, -24 * g, 300 * g, 1.5))
    // The water goes on up until it covers it all, and the ink settles.
    after(.75, () => move(G.TOP, -80, 7, 5))
    after(1.55, () => move(G.POOL, pool(), 7, 5))
    after(2.95, land)
    after(5.2, () => words(false))
  }
  const land = () => {
    if (s.shown) return
    s.shown = true
    s.vee(true)
    s.go(s.step, true)
  }
  // Somebody goes on while it falls.
  const hurry = () => {
    timers = []
    falling = null
    tuck(0)
    s.rest()
    words(true)
    move(G.TOP, -80, 26, 10)
    after(2.6, () => words(false))
    land()
  }
  // Painted, with nothing to wait for.
  s.settled = () => {
    timers = []
    falling = null
    hit = -1
    s.shown = true
    put(G.TOP, -80)
    put(G.POOL, pool())
    put(G.LATE, LATES[s.step])
    root.classList.add('dyed')
    root.classList.remove('brushed')
  }
  // All of it goes back into the notch, and a new drop falls.
  s.again = () => {
    if (calm.matches || ink.plain || !s.shown) return
    timers = []
    s.shown = false
    s.merge()
    for (const n of [0, 1, 2]) s.drain(n)
    s.rest()
    words(true)
    put(G.POOL, s.H * 1.35)
    move(G.DRINK, 5200, 60, 15)
    s.warm(9)
    after(1.0, () => { move(G.DRINK, 0, 60, 15); root.classList.remove('dyed') })
    after(1.1, begin)
  }

  // ---- the words ----
  const tops = []
  const pool = () => Math.min(s.H * POOLS[s.step], (tops[s.step] ?? s.H) - s.H * .115)
  // They are painted with the water while the ink goes over them, or some glass:
  // each point of them is dark or white, whichever is read better there.
  let brushed = 0
  const words = (on) => {
    if (ink.plain) return
    if (on) {
      inscribe()
      brushed = 1
      root.classList.add('brushed', 'dyed')
    } else {
      brushed = 0
      root.classList.remove('brushed')
    }
    wake()
  }
  s.under = (on) => { if (on !== !!brushed && s.shown && !root.classList.contains('plain')) words(on) }
  // It takes a while, so it is done before it is needed, and once.
  let written = ''
  const inscribe = () => {
    const now = [s.step, s.W, s.H, devicePixelRatio].join()
    if (now !== written) ink.words(write())
    written = now
  }
  const write = () => {
    const paper = document.createElement('canvas'), k = Math.min(devicePixelRatio || 1, 2), from = stage.getBoundingClientRect()
    paper.width = Math.round(s.W * k)
    paper.height = Math.round(s.H * k)
    const to = paper.getContext('2d', { willReadFrequently: true })
    to.scale(k, k)
    to.fillStyle = '#000'
    to.fillRect(0, 0, s.W, s.H)
    const part = s.words()
    for (const el of part.querySelectorAll('.btn, .key, .choice, .choice i')) {
      const r = el.getBoundingClientRect(), cs = getComputedStyle(el)
      to.fillStyle = el.matches('.btn:not(.less)') ? '#f0f' : 'rgb(46 0 0)'
      to.beginPath()
      to.roundRect(r.left - from.left, r.top - from.top, r.width, r.height, Math.min(parseFloat(cs.borderRadius) || 0, r.height / 2))
      to.fill()
    }
    const walk = document.createTreeWalker(part, NodeFilter.SHOW_TEXT)
    for (let node; (node = walk.nextNode());) {
      const el = node.parentElement, cs = getComputedStyle(el), range = document.createRange()
      if (!el.offsetParent || !node.data.trim()) continue
      to.font = cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily
      to.letterSpacing = cs.letterSpacing === 'normal' ? '0px' : cs.letterSpacing
      to.wordSpacing = cs.wordSpacing
      to.fillStyle = el.closest('.btn:not(.less)') ? '#fff' : '#f00'
      const rise = to.measureText('x').fontBoundingBoxAscent
      for (const m of node.data.matchAll(/\S+/g)) {
        range.setStart(node, m.index)
        range.setEnd(node, m.index + m[0].length)
        const r = range.getClientRects()[0]
        if (r) to.fillText(m[0], r.left - from.left, r.top - from.top + rise)
      }
    }
    return paper
  }
  // What is on the stage now, with its words, as a picture of the screen has it.
  s.snap = () => {
    if (ink.plain) return null
    const was = brushed
    inscribe()
    brushed = 1
    ink.draw(look(), 0)
    brushed = was
    wake()
    return canvas
  }
  const parts = [...root.querySelectorAll('.words')]
  s.words = () => parts[Math.max(s.step, 0)]

  // ---- the steps ----
  s.go = (step, first) => {
    if (step === s.step && !first) return
    const was = s.step
    s.step = step
    parts.forEach((el, i) => el.classList.toggle('on', i === step))
    root.dataset.step = step
    if (brushed && was !== step && s.shown) words(false)
    if (was < 0) return
    if (!s.shown) return hurry()
    move(G.POOL, pool(), 3.2, 3.4)
    if (was === step) move(G.POOL, pool(), 7, 5)
    move(G.LATE, LATES[step], 5, 4.5)
    // Going back, the notch drinks what is left over the water.
    if (!first && !calm.matches) {
      s.never(drinks)
      move(G.DRINK, step < was ? 2600 : 0, 30, 11)
      if (step < was) {
        words(true)
        drinks = after(3.4, () => { move(G.DRINK, 0, 30, 11); drinks = after(5.2, () => words(false)) })
      }
    }
    s.warm(9)
    if (calm.matches) steady()
    s.onstep?.(step, was)
    if (!first) s.drip(true)
  }
  const steady = () => { if (!ink.plain) { ink.soak(look()); wake() } }

  // ---- everything the painter has to know ----
  const a = new Float32Array(LOOK * 4)
  const look = () => {
    const { W, H, cx, g } = s
    a.set([W, H, a[2], time % 600, clamp(G.HANG.x, 0, 1), G.BLACK.x, Math.max(0, G.EDGE.x), brushed,
      clamp(G.LATE.x, 0, 1), Math.max(0, G.JOIN.x), Math.max(0, G.NECK.x), clamp(G.CROSS.x, 0, 1),
      cx, Math.max(1, G.NOTCH_W.x), Math.max(1, (G.NOTCH_H.x - G.NOTCH_T.x) / 2), Math.max(1, Math.min(G.NOTCH_R.x, (G.NOTCH_H.x - G.NOTCH_T.x) / 2)),
      (G.NOTCH_H.x + G.NOTCH_T.x) / 2, G.TOP.x, hit < 0 || clock - hit > 6 ? -1 : clock - hit, Math.max(0, G.DRINK.x),
      (P[0].x.x + P[1].x.x) / 2, (P[0].y.x + P[1].y.x) / 2, 27 * g * (.7 + .3 * s.fit) * (1 - .4 * clamp(G.CROSS.x, 0, 1)), G.POOL.x])
    const end = [cx - G.NOTCH_W.x - 60 * g, -1, cx + G.NOTCH_W.x + 60 * g, G.NOTCH_H.x + 60 * g]
    P.forEach((o, n) => {
      const cos = Math.cos(o.t.x), sin = Math.sin(o.t.x), w = Math.max(1, o.w.x), h = Math.max(1, o.h.x), j = jets[n], at = 24 + n * 8
      a.set([o.x.x, o.y.x, w, h, Math.max(1, o.r.x), o.t.x, there[n] ? 1 : 0, clamp(o.ink.x, 0, 1)], at)
      a.set([o.x.v, o.y.v, cos, sin], 48 + n * 4)
      a.set([j.x ?? 0, j.y ?? 0, j.r ?? 1, clock < j.until ? j.ink : 0, j.vx ?? 0, j.vy ?? 0], 64 + n * 8)
      if (!there[n]) return
      const x = w * Math.abs(cos) + h * Math.abs(sin) + 170, y = w * Math.abs(sin) + h * Math.abs(cos) + 170
      end[0] = Math.min(end[0], o.x.x - x)
      end[1] = Math.min(end[1], o.y.x - y)
      end[2] = Math.max(end[2], o.x.x + x)
      end[3] = Math.max(end[3], o.y.x + y)
    })
    // The drops of the launcher: see "the bar and its drops" in island.js.
    const big = Math.max(0, G.DR0.x)
    a.set([G.DX0.x, G.DX1.x, G.DX2.x, G.DY.x, big, Math.max(0, G.DR1.x), Math.max(0, G.DR2.x), Math.max(0, G.DJ.x)], 124)
    if (big >= 1) {
      end[0] = Math.min(end[0], G.DX0.x - big - 170)
      end[1] = Math.min(end[1], G.DY.x - big - 170)
      end[2] = Math.max(end[2], Math.max(G.DX0.x, G.DX1.x, G.DX2.x) + big + 170)
      end[3] = Math.max(end[3], G.DY.x + big + 170)
    }
    a.set(end, 92)
    a[60] = hand.x
    a[61] = hand.y
    // The pad is on the second piece, and goes with it.
    const bar = P[1], seen = there[1] && !s.isV && s.bar ? smooth((bar.w.x * 2 / s.bar - .93) / .055) * smooth(1.5 - Math.abs(bar.y.to - bar.y.x) / 14) : 0, lift = clamp(G.LENS.x, 0, 1.2)
    a.set([bar.x.x - bar.w.x + G.BAR_X.x, bar.y.x, seen * (G.BAR_W.x / 2 + 6 * lift), bar.h.x - 4 + 7 * lift, G.RED.x, G.GREEN.x, G.BLUE.x, clamp(lift, 0, 1)], 96)
    a.set([voice.x, voice.y, voice.on && !calm.matches ? 36 * g : 0, voice.wave, voice.beat / BEAT, ...voice.levels], 104)
    return a
  }

  // ---- frames ----
  let asleep = true, alarm = 0, last = 0, slow = 0, refresh = 1 / 60, gone = 0, lit = true
  const still = (o) => Math.abs(o.to - o.x) < .05 && Math.abs(o.v) < .5
  const frame = (now) => {
    let gap = (now - last) / 1000
    if (gap > .003 && gap < .05) refresh += (clamp(gap, 1 / 144, 1 / 50) - refresh) * (gap < refresh ? .2 : .02)
    if (!ink.due(refresh)) return requestAnimationFrame(frame)
    last = now
    ink.hear(gap, refresh)
    // Too much even as rough as it gets: without a graphics card, most likely.
    slow = ink.level > 4 && gap > .09 ? slow + 1 : 0
    if (slow > 6) { slow = 0; give_up() }
    const dt = clamp(gap, .001, .05)
    clock += dt
    for (const t of [...timers].sort((p, q) => p.at - q.at)) if (t.at <= clock && timers.includes(t)) { s.never(t); t.what() }
    // Small even steps: the stiffest ones stay calm at any rate.
    for (let left = dt; left > 1e-6; left -= 1 / 240) {
      const d = Math.min(left, 1 / 240)
      for (const o of all) { o.v += (o.pull * (o.to - o.x) - o.drag * o.v) * d; o.x += o.v * d }
    }
    if (falling !== null && P[0].y.x + P[0].h.x * .6 >= falling) splash(falling)
    rate = calm.matches || ink.plain ? 0 : clock < warmth || !s.shown ? Math.min(1, rate + dt * 4) : Math.max(0, rate - dt / 2.4)
    // It ends slower and slower, not all at once.
    const go = dt * smooth(rate)
    time += go
    look()
    if (go > 0) {
      a[62] = clamp((hand.x - hand.wx) / dt, -1600, 1600)
      a[63] = clamp((hand.y - hand.wy) / dt, -1600, 1600)
    }
    hand.wx = hand.x
    hand.wy = hand.y
    s.follow?.(dt)
    ink.draw(a, go)
    gone++
    if (!lit) { asleep = true; return }
    if (rate > 0 || falling !== null || !all.every(still) || s.busy?.()) return requestAnimationFrame(frame)
    // Nothing moves: nothing is painted until something happens.
    asleep = true
    for (const o of all) put(o, o.to)
    if (timers.length) alarm = setTimeout(() => { clock = Math.max(clock, Math.min(...timers.map((t) => t.at))); wake() }, Math.max(0, Math.min(...timers.map((t) => t.at)) - clock) * 1000)
  }
  const wake = s.wake = () => {
    if (!asleep || !lit || !s.W) return
    asleep = false
    clearTimeout(alarm)
    last = performance.now() - 1000 * refresh
    requestAnimationFrame(frame)
  }
  s.stats = () => ({ frames: gone, asleep, rate, level: ink.level, took: ink.took, plain: !!ink.plain, refresh, canvas: [canvas?.width, canvas?.height] })

  // ---- its size ----
  const measure = (anew) => {
    const r = stage.getBoundingClientRect(), first = !s.W
    const w = r.width, h = Math.round(r.height), changed = first || anew || w !== s.W || Math.abs(h - s.H) > 1
    s.W = w
    s.H = h
    s.cx = w / 2
    s.g = clamp(h / 956, .74, 1.3)
    s.notch = { w: w < 500 ? 72 : 92, h: 32, r: 10 }
    parts.forEach((el, i) => { tops[i] = el.firstElementChild.getBoundingClientRect().top - r.top })
    const room = tops[0] - s.notch.h
    s.mid = Math.round(s.notch.h + room * .47)
    s.fit = clamp(room / (330 * s.g), .5, 1.25)
    if (!changed) return
    ink.size(w, h, devicePixelRatio || 1)
    if (first) {
      s.rest()
      for (const o of all) put(o, o.to)
      put(G.NECK, 46 * s.g)
      put(G.EDGE, 12)
      put(G.POOL, h * 1.35)
      put(G.TOP, h + 60)
      s.colour(RED)
      for (const n of [0, 1, 2]) tuck(n)
    } else {
      if (s.shown) { move(G.POOL, pool(), 60, 16); G.POOL.x = pool() }
      if (s.shown && !ink.plain) ink.soak(look())
      if (s.isV) s.vee()
      s.onsize?.()
      if (brushed) words(true)
    }
    wake()
  }
  s.topOf = (i) => tops[i]
  await document.fonts.ready
  measure()
  let wait
  new ResizeObserver(() => { clearTimeout(wait); wait = setTimeout(() => measure(), 120) }).observe(stage)
  new IntersectionObserver(([e]) => { lit = e.isIntersecting; if (lit) wake() }).observe(stage)
  calm.addEventListener('change', () => { if (calm.matches) { s.settled(); steady() } })

  // ---- the pointer stirs the water ----
  const touch = (x, y, fresh) => {
    const r = stage.getBoundingClientRect()
    if (y < r.top || y > r.bottom) return
    hand.x = x - r.left
    hand.y = y - r.top
    if (fresh) { hand.wx = hand.x; hand.wy = hand.y }
    if (s.shown && !calm.matches) s.warm(2.5)
  }
  let inside = false
  root.addEventListener('pointermove', (e) => { if (e.pointerType !== 'touch') { touch(e.clientX, e.clientY, !inside); inside = true } }, { passive: true })
  root.addEventListener('pointerleave', () => { inside = false })
  root.addEventListener('touchstart', (e) => touch(e.touches[0].clientX, e.touches[0].clientY, true), { passive: true })
  root.addEventListener('touchmove', (e) => touch(e.touches[0].clientX, e.touches[0].clientY), { passive: true })

  // The drop falls only for who is there to see it.
  s.start = (step) => {
    s.go(step)
    if (calm.matches || ink.plain || step > 0) {
      s.settled()
      ink.soak(look())
      s.vee(!calm.matches)
      s.go(step, true)
      if (!calm.matches) s.warm(5)
    } else {
      inscribe()
      begin()
      s.warm(12)
    }
    wake()
  }
  return s
}

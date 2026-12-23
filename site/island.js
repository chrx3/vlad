// A working Vlad for the page: the same shapes, springs and glass as the app, drawn
// with WebGL over the landscape. Without WebGL2 the page shows a recording instead.
// How a lens bends its rim was learnt from https://github.com/bilalgursen/liquid-glass (MIT).

const VERTEX = '#version 300 es\nin vec2 a; void main() { gl_Position = vec4(a, 0., 1.); }'
const FRAGMENT = `#version 300 es
precision highp float;
uniform sampler2D under;
uniform vec2 size;
uniform float dpr;
uniform vec4 body;      // centre and half size
uniform vec4 form;      // corner, how far it melts into the edge, top of the red, its length
uniform vec3 pull;      // direction and amount of the stretch
uniform vec4 bar;       // centre and half size
uniform vec4 look;      // open, docked, bar, light
uniform vec4 notch;     // centre, half width, height, corner
out vec4 color;

float box(vec2 p, vec2 h, float r) {
  vec2 q = abs(p) - h + r;
  return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r;
}
float melt(float a, float b, float k) {
  float h = max(k - abs(a - b), 0.) / k;
  return min(a, b) - h * h * k * .25;
}
float island(vec2 p) {
  vec2 q = p - body.xy;
  float along = dot(q, pull.xy);
  q = pull.xy * along / (1. + pull.z) + (q - pull.xy * along) * (1. + pull.z * .55);
  return melt(box(q, body.zw, form.x), p.y + 1.5, form.y);
}
float tabs(vec2 p) { return box(p - bar.xy, bar.zw, bar.w); }
vec3 seen(vec2 p) { return texture(under, p / size).rgb; }
vec3 frosted(vec2 p, float r) {
  if (r < .6) return seen(p);
  float lod = max(log2(r * dpr * .55), 0.);
  vec3 sum = vec3(0.);
  for (int i = 0; i < 14; i++) {
    float t = float(i) + .5, a = t * 2.39996;
    sum += textureLod(under, (p + vec2(cos(a), sin(a)) * r * sqrt(t / 14.)) / size, lod).rgb;
  }
  return sum / 14.;
}
// What is seen through a pane whose rim is "rim" wide, "deep" points in from its outline.
vec3 through(vec2 p, vec2 n, float deep, float rim, float frost) {
  float t = 1. - clamp(deep / rim, 0., 1.);
  float bend = rim * .95 * (1. - sqrt(max(1. - t * t, 0.)));
  float blur = frost * smoothstep(3., rim * 1.1, deep);
  vec3 c = frosted(p - n * bend, blur);
  if (t > .02) {
    c.r = mix(c.r, seen(p - n * bend * 1.07).r, 1. - smoothstep(0., 2., blur));
    c.b = mix(c.b, seen(p - n * bend * .93).b, 1. - smoothstep(0., 2., blur));
  }
  return c;
}
float shine(vec2 n, float deep, float sides) {
  float line = smoothstep(1.7, .3, abs(deep - .9));
  float side = pow(abs(dot(n, normalize(vec2(.35, .94)))), 3.);
  return line * (sides + .75 * side);
}
void main() {
  vec2 p = vec2(gl_FragCoord.x, size.y * dpr - gl_FragCoord.y) / dpr;
  vec3 c = seen(p);
  vec2 e = vec2(.6, 0.);

  float d = island(p);
  if (d < 60.) {
    float shade = exp(-max(island(p - vec2(0., 12.)), 0.) / 20.) * .3 * step(0., d);
    c *= 1. - shade * smoothstep(8., 60., body.y + body.w - notch.z);
  }
  if (d < 1.) {
    vec2 n = vec2(island(p + e.xy) - island(p - e.xy), island(p + e.yx) - island(p - e.yx));
    n /= max(length(n), .0001);
    float deep = max(-d, 0.);
    float rim = min(min(body.z, body.w), mix(34., 26., look.x));
    vec3 g = through(p, n, deep, rim, 15. * look.x);
    float inner = smoothstep(4., 34., deep) * look.x;
    g = mix(g, g * vec3(.44, .40, .41) + vec3(.02, .008, .01), inner);
    // The red falls from the top: black where it passes for the notch, clear at the end.
    float fall = clamp((p.y - form.z) / form.w, 0., 1.);
    float warm = smoothstep(0., 1., fall / .62);
    vec3 red = mix(vec3(.36, .035, .05), vec3(.74, .085, .11), warm);
    red *= mix(1., smoothstep(notch.z * .8, notch.z + 34., p.y), look.y);
    float cover = 1. - smoothstep(.12, 1., fall);
    cover *= mix(.72, 1., max(look.x, look.y));
    g = mix(g, red, cover);
    float t = 1. - clamp(deep / rim, 0., 1.);
    float lit = 1. - look.y * (1. - smoothstep(notch.z, notch.z + 46., p.y));
    g += (shine(n, deep, mix(.3, .1, look.x)) + t * t * t * .10 + max(-n.y, 0.) * t * .05) * lit;
    // A drop gathers the light on the far side.
    vec2 s = (p - body.xy) / body.zw;
    g += (1. - look.x) * (1. - look.y) * (smoothstep(.55, 0., length(s - vec2(-.3, -.42))) * .28 + smoothstep(.7, 0., length(s - vec2(.25, .55))) * .16);
    c = mix(c, g, clamp(.5 - d * dpr, 0., 1.));
  }
  if (look.z > .01) {
    float b = tabs(p);
    if (b < 1.) {
      vec2 n = vec2(tabs(p + e.xy) - tabs(p - e.xy), tabs(p + e.yx) - tabs(p - e.yx));
      n /= max(length(n), .0001);
      float deep = max(-b, 0.);
      vec3 g = through(p, n, deep, 16., 7.);
      g = mix(g, g * .38 + vec3(.02, .006, .01), smoothstep(1., 14., deep) * .95);
      g += shine(n, deep, .12) * .6;
      c = mix(c, g, clamp(.5 - b * dpr, 0., 1.) * look.z);
    }
  }
  // The notch itself, which nothing covers.
  float hole = melt(box(p - vec2(notch.x, 0.), notch.yz, notch.w), p.y + 1., 9.);
  c = mix(c, vec3(0.), clamp(.5 - hole * dpr, 0., 1.));
  color = vec4(c, 1.);
}`

const clamp = (v, a, b) => Math.min(Math.max(v, a), b)
const ease = (v, a, b) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t) }
const still = matchMedia('(prefers-reduced-motion: reduce)')

const spring = (at, stiff = 230, damp = 25) => ({ at, to: at, v: 0, stiff, damp })
const step = (s, dt) => {
  s.v += ((s.to - s.at) * s.stiff - s.v * s.damp) * dt
  s.at += s.v * dt
}
const calm = (s) => Math.abs(s.to - s.at) < .05 && Math.abs(s.v) < .5

export async function start(scene) {
  const said = JSON.parse(scene.querySelector('.isle-words').textContent)
  const canvas = document.createElement('canvas')
  canvas.className = 'glass'
  canvas.setAttribute('aria-hidden', 'true')
  const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'low-power' })
  if (!gl) return false
  const program = gl.createProgram()
  for (const [kind, text] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
    const shader = gl.createShader(kind)
    gl.shaderSource(shader, text)
    gl.compileShader(shader)
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) { console.warn(gl.getShaderInfoLog(shader)); return false }
    gl.attachShader(program, shader)
  }
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return false
  gl.useProgram(program)
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW)
  const corner = gl.getAttribLocation(program, 'a')
  gl.enableVertexAttribArray(corner)
  gl.vertexAttribPointer(corner, 2, gl.FLOAT, false, 0, 0)
  const at = Object.fromEntries(['size', 'dpr', 'body', 'form', 'pull', 'bar', 'look', 'notch'].map((n) => [n, gl.getUniformLocation(program, n)]))

  const land = new Image()
  land.src = getComputedStyle(scene).backgroundImage.slice(5, -2)
  try { await land.decode() } catch { return false }

  // ---- the pieces ----
  const isle = document.createElement('div')
  isle.className = 'isle'
  isle.setAttribute('role', 'group')
  isle.setAttribute('aria-label', said.name)
  isle.innerHTML = `<button class="knob" type="button" aria-expanded="false"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 4.5h6M8.2 5.5H7A1.8 1.8 0 0 0 5.200 7.300v11.400A1.800 1.800 0 0 0 7 20.500h10a1.800 1.800 0 0 0 1.800-1.800V7.300A1.800 1.800 0 0 0 17 5.500h-1.200M9.500 3.500h5a1 1 0 0 1 1 1v1.200a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1V4.500a1 1 0 0 1 1-1zM8.700 11.500h6.600M8.700 15h4.400"/></svg></button>
  <div class="inside"><div class="head"><label><svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="6.800" cy="6.800" r="4.600"/><path d="m10.300 10.300 3.700 3.700"/></svg><input type="search" autocomplete="off" spellcheck="false"></label><span></span><button class="loose" type="button"></button><button class="shut" type="button"><svg viewBox="0 0 16 16" aria-hidden="true"><path d="m4 4 8 8m0-8-8 8"/></svg></button></div><div class="list" tabindex="-1"></div></div>
  <div class="tabs"></div><p class="told" role="status"></p>`
  scene.prepend(canvas)
  scene.append(isle)
  const $ = (q) => isle.querySelector(q)
  const [knob, inside, head, input, loose, shut, list, tabs, told] = ['.knob', '.inside', '.head', 'input', '.loose', '.shut', '.list', '.tabs', '.told'].map($)
  input.placeholder = said.search
  input.setAttribute('aria-label', said.search)
  shut.setAttribute('aria-label', said.close)
  const words = [...scene.querySelectorAll('.words, .hint')]

  // ---- the history ----
  const now = Date.now()
  const clips = said.clips.map((c, id) => ({ ...c, id, when: now - c.ago * 60000 }))
  let filter = 'all', picked = -1, order = []
  for (const [key, name] of said.filters) {
    const b = document.createElement('button')
    b.type = 'button'
    b.textContent = name
    b.dataset.key = key
    b.setAttribute('aria-pressed', String(key === filter))
    b.addEventListener('click', () => {
      filter = key
      for (const o of tabs.children) o.setAttribute('aria-pressed', String(o === b))
      fill()
    })
    tabs.append(b)
  }
  const plain = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
  const kind = (c) => (c.image ? 'images' : /^https?:\/\/\S+$/.test(c.text) ? 'links' : 'texts')
  const clock = (t) => new Date(t).toLocaleTimeString(said.lang, { hour: '2-digit', minute: '2-digit', hour12: false })
  const day = (t) => new Date(t).toDateString()
  const card = (c) => {
    const b = document.createElement('button')
    b.type = 'button'
    b.className = 'card'
    const meta = document.createElement('small')
    meta.textContent = clock(c.when) + ' · ' + c.app
    if (c.image) {
      const img = new Image()
      img.src = said.root + c.image
      img.alt = c.text
      img.width = c.w
      img.height = c.h
      img.draggable = false
      b.classList.add('pic')
      b.append(img)
    } else if (/^#[0-9a-f]{6}$/i.test(c.text)) {
      const dot = document.createElement('i')
      dot.style.background = c.text
      const p = document.createElement('code')
      p.textContent = c.text
      b.append(dot, p)
      b.classList.add('dye')
    } else if (kind(c) === 'links') {
      const u = new URL(c.text), host = document.createElement('b'), p = document.createElement('span')
      host.textContent = u.host.replace(/^www\./, '')
      p.textContent = u.pathname === '/' ? '' : u.pathname
      b.append(host, p)
    } else {
      const p = document.createElement(c.code ? 'code' : 'span')
      p.textContent = c.text.length > 400 ? c.text.slice(0, 400) + '…' : c.text
      b.append(p)
    }
    b.append(meta)
    b.addEventListener('click', () => take(c, b, meta))
    return b
  }
  const fill = () => {
    const q = plain(input.value.trim())
    const hits = clips.filter((c) => (filter === 'all' || kind(c) === filter) && plain(c.text + ' ' + c.app).includes(q)).sort((a, b) => b.when - a.when)
    list.replaceChildren()
    list.scrollTop = 0
    picked = -1
    order = []
    if (!hits.length) {
      const p = document.createElement('p')
      p.className = 'none'
      p.textContent = said.none
      list.append(p)
      return
    }
    const today = day(Date.now()), before = day(Date.now() - 864e5)
    let last, columns
    for (const c of hits) {
      const d = day(c.when)
      if (d !== last) {
        last = d
        const h = document.createElement('h3')
        h.textContent = d === today ? said.today : d === before ? said.yesterday : new Date(c.when).toLocaleDateString(said.lang, { day: 'numeric', month: 'long' })
        const wall = document.createElement('div')
        wall.className = 'wall'
        columns = Array.from({ length: panel.w >= 540 ? 3 : 2 }, () => wall.appendChild(document.createElement('div')))
        list.append(h, wall)
      }
      const b = card(c)
      columns.reduce((a, o) => (o.offsetHeight < a.offsetHeight - 2 ? o : a)).append(b)
      order.push(b)
    }
  }
  const tell = (text) => { told.textContent = ''; told.textContent = text }
  async function take(c, b, meta) {
    let ok = true
    try {
      if (c.image) {
        const img = b.querySelector('img'), to = document.createElement('canvas')
        to.width = img.naturalWidth
        to.height = img.naturalHeight
        to.getContext('2d').drawImage(img, 0, 0)
        await navigator.clipboard.write([new ClipboardItem({ 'image/png': new Promise((done) => to.toBlob(done, 'image/png')) })])
      } else await navigator.clipboard.writeText(c.text)
    } catch { ok = false }
    meta.textContent = ok ? said.copied : said.failed
    b.classList.toggle('done', ok)
    tell(meta.textContent)
    setTimeout(() => { meta.textContent = clock(c.when) + ' · ' + c.app; b.classList.remove('done') }, 1500)
  }
  // What is copied on this page goes in too, and never leaves it.
  const keep = (text) => {
    text = text.trim()
    if (!text) return
    const old = clips.findIndex((c) => c.text === text)
    if (old >= 0) clips.splice(old, 1)
    clips.push({ id: clips.length, text, app: said.here, when: Date.now(), code: /[{};]|^(brew|git|cd|npm) /m.test(text) })
    fill()
    body.h.v += open ? 60 : 260
    body.w.v += open ? 60 : 320
    wake()
  }
  document.addEventListener('copy', (e) => {
    const box = e.target
    keep(box instanceof HTMLInputElement ? box.value.slice(box.selectionStart, box.selectionEnd) : String(getSelection()))
  })
  addEventListener('vlad-copy', (e) => keep(e.detail))

  // ---- where everything is ----
  const NOTCH = { w: 188, h: 32 }, DROP = 84, BAR = 44
  let W = 0, H = 0, cx = 0, dpr = 1, open = false, docked = true, hover = false, drag = null, tug = 0
  const panel = { w: 640, h: 460 }
  const pos = { x: 0, y: 0 }
  const body = {
    x: spring(0, 420, 34), top: spring(-40, 420, 34), w: spring(NOTCH.w, 250, 23), h: spring(NOTCH.h, 250, 23),
    r: spring(12, 250, 26), k: spring(20, 200, 26), show: spring(0, 170, 26), dock: spring(1, 260, 30),
  }
  const springs = Object.values(body)
  const aim = () => {
    const to = (s, v) => { s.to = v }
    to(body.show, open ? 1 : 0)
    to(body.dock, docked ? 1 : 0)
    if (docked) {
      to(body.x, cx)
      to(body.top, 0)
      to(body.w, open ? panel.w - tug * .12 : NOTCH.w + (hover ? 18 : 0) - tug * .3)
      to(body.h, (open ? panel.h : NOTCH.h + (hover ? 11 : 0)) + tug * .55)
      to(body.r, open ? 36 : 13 + tug * .1)
      to(body.k, open ? 30 : 16)
    } else {
      const w = open ? panel.w : DROP, h = open ? panel.h : DROP
      if (!drag) {
        pos.x = clamp(pos.x, w / 2 + 10, W - w / 2 - 10)
        pos.y = clamp(pos.y, 14, Math.max(H - h - (open ? 74 : 16), 14))
      }
      to(body.x, pos.x)
      to(body.top, pos.y)
      to(body.w, w)
      to(body.h, h)
      to(body.r, open ? 36 : DROP / 2)
      to(body.k, 110)
    }
    // In the hand it goes with the pointer.
    for (const s of [body.x, body.top]) { s.stiff = drag && !docked ? 1500 : 420; s.damp = drag && !docked ? 74 : 32 }
  }

  // ---- what is under the glass ----
  const plainLand = gl.createTexture(), fullLand = gl.createTexture()
  const upload = (texture, from) => {
    gl.bindTexture(gl.TEXTURE_2D, texture)
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, from)
    gl.generateMipmap(gl.TEXTURE_2D)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
  }
  // The words of the page as they stand, so that the glass can bend them.
  const drawWords = (to) => {
    const from = scene.getBoundingClientRect()
    for (const part of words) {
      for (const el of part.querySelectorAll('.btn, img')) {
        const r = el.getBoundingClientRect(), x = r.left - from.left, y = r.top - from.top
        if (el.tagName === 'IMG') to.drawImage(el, x, y, r.width, r.height)
        else {
          to.fillStyle = getComputedStyle(el).backgroundColor
          to.beginPath()
          to.roundRect(x, y, r.width, r.height, r.height / 2)
          to.fill()
        }
      }
      const walk = document.createTreeWalker(part, NodeFilter.SHOW_TEXT)
      for (let node; (node = walk.nextNode());) {
        const cs = getComputedStyle(node.parentElement), range = document.createRange()
        to.font = cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily
        to.letterSpacing = cs.letterSpacing === 'normal' ? '0px' : cs.letterSpacing
        to.wordSpacing = cs.wordSpacing
        to.fillStyle = cs.color
        const rise = to.measureText('x').fontBoundingBoxAscent
        for (const m of node.data.matchAll(/\S+/g)) {
          range.setStart(node, m.index)
          range.setEnd(node, m.index + m[0].length)
          const r = range.getClientRects()[0]
          if (r) to.fillText(m[0], r.left - from.left, r.top - from.top + rise)
        }
        if (cs.textDecorationLine.includes('underline')) {
          range.selectNodeContents(node)
          for (const r of range.getClientRects()) to.fillRect(r.left - from.left, r.top - from.top + rise + 3, r.width, 1)
        }
      }
    }
  }
  let zones = [], over = null
  const measure = () => {
    const r = scene.getBoundingClientRect(), css = getComputedStyle(scene)
    dpr = Math.min(devicePixelRatio || 1, 2)
    W = r.width
    H = Math.round(r.height)
    canvas.width = Math.round(W * dpr)
    canvas.height = Math.round(H * dpr)
    canvas.style.height = H + 'px'
    const probe = scene.querySelector('.probe').getBoundingClientRect()
    cx = probe.left - r.left
    panel.w = Math.min(640, W - 20)
    panel.h = probe.height
    NOTCH.w = W < 500 ? 150 : 188
    if (docked) pos.x = cx
    const paper = document.createElement('canvas')
    paper.width = canvas.width
    paper.height = canvas.height
    const to = paper.getContext('2d')
    to.scale(dpr, dpr)
    const wide = parseFloat(css.backgroundSize), left = parseFloat(css.backgroundPositionX)
    to.fillStyle = css.getPropertyValue('--ground')
    to.fillRect(0, 0, W, H)
    to.drawImage(land, left, 0, wide, wide * land.naturalHeight / land.naturalWidth)
    const veil = getComputedStyle(scene, '::before')
    if (veil.display !== 'none') {
      const w = parseFloat(veil.width), g = to.createLinearGradient(0, 0, w, 0)
      g.addColorStop(0, 'rgb(24 4 10 / .5)')
      g.addColorStop(.55, 'rgb(24 4 10 / .42)')
      g.addColorStop(1, 'rgb(24 4 10 / 0)')
      to.fillStyle = g
      to.fillRect(0, 0, w, H)
    }
    upload(plainLand, paper)
    drawWords(to)
    upload(fullLand, paper)
    over = null
    zones = words.flatMap((w) => [...w.children].length ? [...w.children] : [w]).map((el) => {
      const z = el.getBoundingClientRect()
      return [z.left - r.left, z.top - r.top, z.right - r.left, z.bottom - r.top]
    })
    inside.style.width = panel.w + 'px'
    inside.style.height = panel.h + 'px'
    gl.viewport(0, 0, canvas.width, canvas.height)
    fill()
    aim()
    wake()
  }

  // ---- frames ----
  let asleep = true, before = 0, lit = true
  const draw = () => {
    const { x, top, w, h, r, k, show, dock } = body
    const s = clamp(show.at, 0, 1.05), low = top.at + h.at
    const speed = Math.hypot(x.v, top.v), stretch = drag && docked ? 0 : clamp(speed / 5200, 0, .3) * (1 - .88 * clamp(s, 0, 1)) * (1 - clamp(dock.at, 0, 1))
    // Docked, the box starts above the edge: only its lower part is seen.
    const up = 40 * clamp(dock.at, 0, 1)
    const half = [Math.max(w.at / 2, 8), Math.max((h.at + up) / 2, 8)]
    const barW = tabs.offsetWidth / 2, barOut = ease(s, .45, 1)
    const barY = low + 14 + BAR / 2 - (1 - barOut) * 46
    gl.uniform2f(at.size, W, H)
    gl.uniform1f(at.dpr, dpr)
    gl.uniform4f(at.body, x.at, low - half[1], half[0], half[1])
    gl.uniform4f(at.form, Math.min(r.at, half[0], half[1]), Math.max(k.at, 4), Math.max(top.at, (NOTCH.h - 8) * clamp(dock.at, 0, 1) * (1 - clamp(s, 0, 1))), clamp(h.at * .42, 34, 190))
    gl.uniform3f(at.pull, speed ? x.v / speed : 1, speed ? top.v / speed : 0, stretch)
    gl.uniform4f(at.bar, x.at, barY, barW * (.5 + .5 * barOut), BAR / 2)
    gl.uniform4f(at.look, clamp(s, 0, 1), clamp(dock.at, 0, 1), barOut, 1)
    gl.uniform4f(at.notch, cx, NOTCH.w / 2, NOTCH.h, 11)
    // Over the words, they are drawn under the glass and the real ones step aside.
    const x0 = x.at - half[0] - 30, x1 = x.at + half[0] + 30, y1 = Math.max(low, barOut > .01 ? barY + BAR / 2 : 0) + 20
    const covers = zones.some((z) => x0 < z[2] && x1 > z[0] && top.at - 30 < z[3] && y1 > z[1])
    if (covers !== over) {
      over = covers
      gl.bindTexture(gl.TEXTURE_2D, covers ? fullLand : plainLand)
      scene.classList.toggle('under', covers)
    }
    gl.drawArrays(gl.TRIANGLES, 0, 3)

    inside.style.transform = 'translate(' + (x.at - panel.w / 2) + 'px,' + Math.max(top.at, 0) + 'px)'
    const cutX = Math.max((panel.w - w.at) / 2, 0), cutY = Math.max(panel.h - low + Math.max(top.at, 0), 0)
    inside.style.clipPath = 'inset(0 ' + cutX + 'px ' + cutY + 'px round 0 0 ' + r.at + 'px ' + r.at + 'px)'
    inside.style.opacity = ease(s, .3, .9)
    inside.style.visibility = tabs.style.visibility = s > .05 ? 'visible' : 'hidden'
    tabs.style.transform = 'translate(' + (x.at - barW) + 'px,' + (barY - BAR / 2) + 'px)'
    tabs.style.opacity = ease(s, .6, 1)
    const kw = Math.max(w.at, 44), kh = Math.max(h.at, 44)
    knob.style.width = kw + 'px'
    knob.style.height = kh + 'px'
    knob.style.transform = 'translate(' + (x.at - kw / 2) + 'px,' + Math.max(top.at, 0) + 'px)'
    knob.style.visibility = open && s > .5 ? 'hidden' : 'visible'
    knob.firstChild.style.opacity = (1 - ease(s, 0, .35)) * (1 - ease(dock.at, 0, .6))
  }
  const frame = (t) => {
    const dt = Math.min((t - before) / 1000, .034)
    before = t
    aim()
    if (still.matches) for (const s of springs) { s.at = s.to; s.v = 0 }
    else for (let i = 0, n = Math.max(1, Math.round(dt * 480)); i < n; i++) for (const s of springs) step(s, dt / n)
    draw()
    if (lit && (drag || !springs.every(calm))) requestAnimationFrame(frame)
    else asleep = true
  }
  function wake() {
    if (!asleep || !lit) return
    asleep = false
    before = performance.now() - 8
    requestAnimationFrame(frame)
  }
  const mark = () => {
    knob.setAttribute('aria-expanded', String(open))
    knob.setAttribute('aria-label', said.open)
    isle.classList.toggle('open', open)
    loose.setAttribute('aria-label', docked ? said.float : said.dock)
    loose.innerHTML = docked
      ? '<svg viewBox="0 0 16 16" aria-hidden="true"><rect x="1.500" y="2.500" width="10" height="7.500" rx="1.800"/><rect class="full" x="7" y="7" width="7.500" height="6" rx="1.600"/></svg>'
      : '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M2.500 2.500h11M8 13.500V5.500m-3.200 3L8 5.300l3.200 3.200"/></svg>'
  }
  const set = (wanted, keys) => {
    if (open === wanted) return
    open = wanted
    if (open) fill()
    else if (isle.contains(document.activeElement) && document.activeElement !== knob) {
      knob.style.visibility = 'visible'
      knob.focus({ preventScroll: true })
    }
    if (!docked) pos.y += open ? -10 : 10
    mark()
    wake()
    if (open && keys) setTimeout(() => input.focus({ preventScroll: true }), 60)
  }
  const land_ = () => { docked = true; tug = 0; pos.x = cx; mark(); wake() }
  const leave = (x, y) => { docked = false; tug = 0; pos.x = x; pos.y = y; mark(); wake() }

  // ---- the hand ----
  const point = (e) => { const r = scene.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top] }
  const hold = (e) => {
    if (e.button || e.target.closest('.head button, input')) return
    const [x, y] = point(e)
    drag = { id: e.pointerId, x, y, gx: x - body.x.at, gy: y - Math.max(body.top.at, 0), moved: false, from: e.currentTarget, trail: [[x, y, e.timeStamp]] }
    e.currentTarget.setPointerCapture(e.pointerId)
  }
  const move = (e) => {
    if (!drag || e.pointerId !== drag.id) return
    const [x, y] = point(e)
    if (!drag.moved && Math.hypot(x - drag.x, y - drag.y) < 5) return
    drag.moved = true
    drag.trail.push([x, y, e.timeStamp])
    if (drag.trail.length > 6) drag.trail.shift()
    if (docked) {
      // It resists, like gum, until it lets go.
      tug = Math.max(y - drag.y, 0) * (open ? .8 : 1)
      if (tug > (open ? 100 : 84) || Math.abs(x - drag.x) > 150) {
        if (!open) { drag.gx = 0; drag.gy = DROP / 2 }
        leave(x - drag.gx, y - drag.gy)
      }
    } else { pos.x = x - drag.gx; pos.y = y - drag.gy }
    wake()
  }
  const release = (e) => {
    if (!drag || e.pointerId !== drag.id) return
    const { moved, trail, from } = drag
    drag = null
    tug = 0
    if (moved && !docked) {
      const a = trail[0], b = trail[trail.length - 1], t = Math.max(b[2] - a[2], 8)
      if (e.timeStamp - b[2] < 60) { pos.x += (b[0] - a[0]) / t * 110; pos.y += (b[1] - a[1]) / t * 110 }
      if (Math.min(pos.y, body.top.at) < 46 && Math.abs(pos.x - cx) < panel.w * .42) land_()
    } else if (!moved && from === knob && e.type === 'pointerup') { from.dataset.done = '1'; set(true) }
    wake()
  }
  for (const el of [knob, head]) {
    el.addEventListener('pointerdown', hold)
    el.addEventListener('pointermove', move)
    el.addEventListener('pointerup', release)
    el.addEventListener('pointercancel', release)
  }
  // Keys and assistive tools click without a pointer.
  knob.addEventListener('click', (e) => { if (e.detail === 0) set(true, true) })
  knob.addEventListener('pointerenter', () => { hover = true; wake() })
  knob.addEventListener('pointerleave', () => { hover = false; wake() })
  shut.addEventListener('click', () => set(false))
  loose.addEventListener('click', () => (docked ? leave(cx, 96) : land_()))
  input.addEventListener('input', fill)
  const pick = (i) => {
    order[picked]?.classList.remove('picked')
    picked = clamp(i, -1, order.length - 1)
    order[picked]?.classList.add('picked')
    order[picked]?.scrollIntoView({ block: 'nearest' })
  }
  isle.addEventListener('keydown', (e) => {
    if (!open || e.target.closest('.tabs, .head button')) return
    const inText = e.target === input && input.value
    if (e.key === 'ArrowDown') pick(picked + 1)
    else if (e.key === 'ArrowUp') pick(picked - 1)
    else if (e.key === 'ArrowRight' && !inText) pick(picked + 1)
    else if (e.key === 'ArrowLeft' && !inText) pick(picked - 1)
    else if (e.key === 'Enter' && e.target === input) (order[picked] ?? order[0])?.click()
    else return
    e.preventDefault()
  })
  addEventListener('keydown', (e) => {
    if (e.ctrlKey && e.altKey && e.code === 'KeyV') { e.preventDefault(); set(!open, true) }
    else if (e.key === 'Escape' && open && isle.contains(document.activeElement)) input.value ? ((input.value = ''), fill()) : set(false)
  })

  canvas.addEventListener('webglcontextlost', () => { lit = false; isle.remove(); canvas.remove(); scene.classList.remove('live', 'under'); dispatchEvent(new Event('vlad-lost')) })
  new IntersectionObserver(([e]) => { lit = e.isIntersecting; if (lit) wake() }).observe(scene)
  scene.classList.add('live')
  await document.fonts.ready
  mark()
  measure()
  for (const s of springs) s.at = s.to
  let wait
  new ResizeObserver(() => { clearTimeout(wait); wait = setTimeout(measure, 80) }).observe(scene)
  if (still.matches) set(true)
  else setTimeout(() => set(true), 650)
  return true
}

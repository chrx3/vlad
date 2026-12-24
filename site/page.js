import { open } from './stage.js'
import { live } from './island.js'

const tour = document.querySelector('.tour')
const said = JSON.parse(document.querySelector('.isle-words').textContent)
let sounds = null
const heard = (name, loud) => { if (sounds) name === 'song' ? sounds.song(true) : sounds.play(name, loud) }

// ---- the steps go with the page ----
const steps = [...document.querySelectorAll('.step')]
const long = () => (tour.offsetHeight - innerHeight) / (steps.length - 1)
const where = () => Math.min(Math.max(Math.round((scrollY - tour.offsetTop) / long()), 0), steps.length - 1)
const goto = (i) => scrollTo({ top: tour.offsetTop + i * long(), behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' })
const step_of = (hash) => steps.findIndex((s) => s.id && '#' + s.id === hash)
document.addEventListener('click', (e) => {
  const a = e.target.closest('a[href^="#"]'), i = a ? step_of(a.hash) : -1
  if (i < 0) return
  e.preventDefault()
  goto(i)
})
if (step_of(location.hash) > 0) scrollTo(0, tour.offsetTop + step_of(location.hash) * long())

const s = await open(tour, heard)
const isle = live(s, said, heard)
s.start(where())
addEventListener('scroll', () => s.go(where()), { passive: true })
addEventListener('resize', () => s.go(where()))
// With the keyboard, one gets to a step by its button.
for (const [i, step] of steps.entries()) step.addEventListener('focusin', () => { if (i !== where()) goto(i) })
tour.addEventListener('click', (e) => { if (e.target.closest('a[download], .btn[href*=".dmg"]')) s.drip() })

// ---- the sound: only if asked for ----
const speaker = document.querySelector('.speaker')
let loud = false
const name_speaker = () => {
  speaker.setAttribute('aria-pressed', String(loud))
  speaker.querySelector('span').textContent = loud ? speaker.dataset.off : speaker.dataset.on
}
const hush = async () => {
  if (speaker.getAttribute('aria-busy') === 'true') return
  loud = !loud
  name_speaker()
  if (sounds) return sounds.want(loud)
  speaker.setAttribute('aria-busy', 'true')
  try {
    sounds = await (await import('./sound.js')).begin(said.root)
    await sounds.ready
    // Up there, it is heard from the first drop.
    if (s.step === 0 && !s.closed() && !s.calm.matches && !s.stats().plain) s.again()
    else sounds.song(false)
    sounds.want(loud)
  } catch (why) {
    console.warn('Vlad: ' + why.message)
    loud = false
    name_speaker()
  }
  speaker.removeAttribute('aria-busy')
}
speaker.addEventListener('click', hush)
addEventListener('keydown', (e) => {
  if (e.key.toLowerCase() === 'm' && sounds && !e.ctrlKey && !e.metaKey && !e.altKey && !e.target.closest?.('input')) hush()
})
let near = true
const here = () => sounds?.near(near && !document.hidden)
new IntersectionObserver(([e]) => { near = e.isIntersecting; here() }, { rootMargin: '-15% 0px' }).observe(tour)
document.addEventListener('visibilitychange', here)

// ---- the commands to install it ----
const copy = document.querySelector('.cmd button')
copy.addEventListener('click', async () => {
  const text = document.querySelector('.cmd code').innerText.trim()
  try {
    await navigator.clipboard.writeText(text)
    copy.textContent = copy.dataset.done
    dispatchEvent(new CustomEvent('vlad-copy', { detail: text }))
  } catch {
    getSelection().selectAllChildren(document.querySelector('.cmd code'))
    copy.textContent = copy.dataset.select
  }
  setTimeout(() => (copy.textContent = copy.dataset.copy), 1800)
})

// For looking at it from outside: it changes nothing.
window.vlad = { stats: s.stats, state: isle.state }

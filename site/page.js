import { start } from './island.js'

// The island of the page works. Where it cannot, a recording takes its place: it
// plays unless the system asks for less motion, and can be paused.
const scene = document.querySelector('.scene')
const video = document.querySelector('.tour video')
const pause = document.querySelector('.pause')
const show = () => {
  pause.setAttribute('aria-pressed', String(video.paused))
  pause.setAttribute('aria-label', video.paused ? pause.dataset.play : pause.dataset.pause)
}
const record = () => {
  scene.classList.add('recorded')
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) video.play().catch(show)
  show()
}
video.addEventListener('play', show)
video.addEventListener('pause', show)
pause.addEventListener('click', () => (video.paused ? video.play() : video.pause()))
addEventListener('vlad-lost', record)
start(scene).then((works) => works || record(), record)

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

// The recording: plays unless the system asks for less motion, and can be paused.
const video = document.querySelector('.tour video')
const pause = document.querySelector('.pause')
const show = () => {
  pause.setAttribute('aria-pressed', String(video.paused))
  pause.setAttribute('aria-label', video.paused ? pause.dataset.play : pause.dataset.pause)
}
video.addEventListener('play', show)
video.addEventListener('pause', show)
pause.addEventListener('click', () => (video.paused ? video.play() : video.pause()))
if (!matchMedia('(prefers-reduced-motion: reduce)').matches) video.play().catch(show)
show()

const copy = document.querySelector('.cmd button')
copy.addEventListener('click', async () => {
  try {
    await navigator.clipboard.writeText(document.querySelector('.cmd code').innerText.trim())
    copy.textContent = copy.dataset.done
  } catch {
    getSelection().selectAllChildren(document.querySelector('.cmd code'))
    copy.textContent = copy.dataset.select
  }
  setTimeout(() => (copy.textContent = copy.dataset.copy), 1800)
})

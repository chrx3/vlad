// The music and the sounds of the welcome tour (native/sound.m). Nothing of this
// is fetched until somebody asks for it.
const LOUD = .7, SONG = .32
// The music, in seconds: where it starts to be music, after its first hit, where
// it goes back to at its end, and its end.
const COMES_IN = 3.2, AGAIN = 19.2, END = 67.2
const NAMES = ['wake', 'drop', 'drip', 'bead', 'open', 'close', 'glass', 'heart']

export async function begin(root) {
  const on = new AudioContext(), out = on.createGain(), all = {}
  out.connect(on.destination)
  const read = async (name) => { all[name] = await on.decodeAudioData(await (await fetch(root + 'media/sounds/' + name + '.m4a')).arrayBuffer()) }
  const music = read('music')
  await Promise.all(NAMES.map(read))
  let song = null, wanted = true, here = true
  const volume = (gain, to, seconds) => {
    gain.gain.cancelScheduledValues(on.currentTime)
    gain.gain.setValueAtTime(gain.gain.value, on.currentTime)
    gain.gain.linearRampToValueAtTime(to, on.currentTime + seconds)
  }
  const settle = () => {
    volume(out, wanted && here ? LOUD : 0, .35)
    // Heard by nobody, it does not play.
    if (wanted && here) on.resume()
    else setTimeout(() => { if (!(wanted && here)) on.suspend() }, 400)
  }
  out.gain.value = 0
  settle()
  return {
    // From its first hit, with the drop, or already going.
    async song(whole) {
      await music
      if (song) song.stop()
      const gain = on.createGain()
      gain.connect(out)
      song = on.createBufferSource()
      song.buffer = all.music
      song.loop = true
      song.loopStart = AGAIN
      song.loopEnd = Math.min(END, all.music.duration)
      song.connect(gain)
      gain.gain.value = whole ? SONG : 0
      if (!whole) volume(gain, SONG, 1.2)
      song.start(0, whole ? 0 : COMES_IN)
    },
    ready: music,
    play(name, loud) {
      if (!all[name] || !wanted || !here) return
      const one = on.createBufferSource(), gain = on.createGain()
      one.buffer = all[name]
      gain.gain.value = loud
      one.connect(gain).connect(out)
      one.start()
    },
    want(yes) { wanted = yes; settle() },
    near(yes) { here = yes; settle() },
  }
}

// Ridge waveform mark: bars on a fixed pitch, wider as they get taller.
import { writeFileSync } from 'node:fs'

const HEIGHTS = [106, 86, 106, 202, 298, 336, 317, 336, 317, 221, 144, 202, 356, 470, 509, 490, 413, 278, 125, 68, 86, 106, 68]
const PITCH = 28.8, INK = '#2c2824', PAPER = '#a89474'
const W = PITCH * (HEIGHTS.length - 1) + 12, H = Math.max(...HEIGHTS)
const n = (v) => +v.toFixed(1)

const bars = HEIGHTS.map((h, i) => {
  const w = h < 250 ? 12 : h < 450 ? 17 : 23
  return `M${n(6 + i * PITCH - w / 2)} ${n((H - h) / 2)}h${w}v${h}h${-w}z`
}).join('')

writeFileSync('logo.svg', `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${n(W)} ${H}"><path d="${bars}" fill="${INK}"/></svg>\n`)
// macOS icon grid: 824pt rounded square centered on a 1024pt canvas.
const s = 560 / W
writeFileSync('AppIcon.svg', `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><rect x="100" y="100" width="824" height="824" rx="185" fill="${PAPER}"/><path transform="translate(${n(512 - (W * s) / 2)} ${n(512 - (H * s) / 2)}) scale(${s.toFixed(4)})" d="${bars}" fill="${INK}"/></svg>\n`)

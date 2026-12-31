// The Hermes plugin with stand-ins for the app:  node tests/hermes_plugin.mjs
import { mkdtempSync, readFileSync, writeFileSync, renameSync, existsSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
const dir = mkdtempSync(join(tmpdir(), 'plug-'))
const src = readFileSync(new URL('../hermes/plugin.js', import.meta.url), 'utf8').replace(/^import .*$/m, 'const host = {}')
writeFileSync(join(dir, 'p.mjs'), src)
const { take, send } = await import(join(dir, 'p.mjs'))
const P = n => join(dir, n)
const files = {
  stat: async (_, n) => ({ ok: true, exists: existsSync(P(n)) }),
  rename: async (_, a, b) => { try { renameSync(P(a), P(b)); return { ok: true } } catch { return { ok: false } } },
  readText: async (_, n) => ({ ok: true, text: readFileSync(P(n), 'utf8') }),
  writeText: async (_, n, t) => { writeFileSync(P(n), t); return { ok: true } }
}
const is = (n, a, b) => { const x = JSON.stringify(a), y = JSON.stringify(b); console.log(x === y ? 'ok   ' + n : `FAIL ${n}: ${x}, not ${y}`) }
const ask = (text, at = Date.now()) => writeFileSync(P('ask.json'), JSON.stringify({ id: '1', at, text }))
is('nothing asked', await take(files), null)
ask('今日の "天気" は？\n2行目')
is('two windows, one takes it', (await Promise.all([take(files), take(files)])).filter(Boolean), ['今日の "天気" は？\n2行目'])
is('no text left behind', readdirSync(dir).filter(n => n.startsWith('taken')).map(n => readFileSync(P(n), 'utf8')), [''])
ask('old', Date.now() - 200000); is('too old', await take(files), null)
let log = [], ready = 3
const h = { newChat: async () => log.push('new'), notify: () => log.push('notify'), composer: { submit: (to, t) => { if (ready-- > 0) return false; log.push(to + ':' + t); return true }, setDraft: async (to, t) => log.push('draft:' + t) } }
is('sent once the box is there', [await send('q', h, async () => {}), log], [true, ['new', 'new:q']])
log = []; ready = 1e9; is('kept when it cannot be sent', [await send('q', h, async () => {}), log], [false, ['new', 'draft:q', 'notify']])

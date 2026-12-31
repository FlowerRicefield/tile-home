/**
 * Questions typed into Tile Home's search bar (Super+F) start a new chat here.
 * Tile Home leaves one in this plugin's own data folder; it is taken away before it is sent.
 */
import { host } from '@hermes/plugin-sdk'

const LATE_MS = 90000
const wait = ms => new Promise(done => setTimeout(done, ms))

export async function take(files, now = Date.now()) {
  const found = await files.stat('data', 'ask.json')
  if (!found.ok || !found.exists) return null
  // Every window runs this. Renaming works for one of them only.
  const name = 'taken-' + now + '-' + Math.random().toString(36).slice(2) + '.json'
  if (!(await files.rename('data', 'ask.json', name)).ok) return null
  const r = await files.readText('data', name)
  await files.writeText('data', name, '')
  try {
    const q = JSON.parse(r.ok ? r.text : '')
    return typeof q.text === 'string' && q.text.trim() && now - q.at < LATE_MS ? q.text : null
  } catch { return null }
}

export async function send(text, h = host, pause = wait) {
  await h.newChat()
  for (let i = 0; i < 40; i++) {
    if (h.composer.submit('new', text)) return true
    await pause(150)
  }
  // Not sent: leave it in the box rather than lose it.
  await h.composer.setDraft('new', text)
  h.notify({ kind: 'warning', message: 'Tile Homeからの質問を送れませんでした。入力欄に残しました。' })
  return false
}

export default {
  id: 'tile-home-ask',
  name: 'Tile Homeの検索から質問する',
  register(ctx) {
    let busy = false
    const look = async () => {
      if (busy || host.state.gateway.get() !== 'open') return
      busy = true
      try {
        const text = await take(ctx.files)
        if (text) await send(text)
      } catch (e) { console.error('tile-home-ask', e) } finally { busy = false }
    }
    const timer = setInterval(look, 700)
    ctx.onDispose(() => clearInterval(timer))
    ctx.files.writeText('data', 'ready.txt', new Date().toISOString() + '\n').catch(() => {})
  }
}

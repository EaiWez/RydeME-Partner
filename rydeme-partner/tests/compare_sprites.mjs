// Run from rydeme-partner. --baseline checks the original build without atlas support.
// Pin the 33fc81f reference geometry and the optimized streams including UVs.
// v0.5.6: service captions (3,12,13), Help counts (10,35), preferences and Diamond lock (38,39,41).
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'

const baseline = process.argv.includes('--baseline')
const glyph = 'rdyeme_glyphs', label = 'rdyeme_labels'
// Verified against label-local glyph replay. Pin UVs as well as submission counts.
// dev.5 changes version glyphs (0,1,11,14,15,33,37) and Ride Types (3,12,13).
// 0.6.2 changes seven version strings and the Configuration scrollbar (37) vs 44d9b26. Peak remains 465.
// XL size-policy audit vs c05554f: only frames 3 and 12 change, in five text runs.
// Correct exact fares, describe three-passenger XL, and replace the old five-seat lock.
// All other draws match; phone peaks stay 465 fallback/reference and 374 optimized.
// UI consistency audit vs 383e3be: 16 text runs in frames 27,28,31,32,43,44,47,48,49.
// Match imperial history distances, precise pickup-grace wording and safety guidance.
// All non-text draws and unchanged text runs match exactly; text placement and style stay fixed.
// Two changed atlas captions use glyph fallback. Existing peaks and equivalence gates stay intact.
const optimized = {
  // Demand map and Dispatcher alerts change the scrollbar in Configuration (37).
  // V0.8.0 changes the version captions on phone screens; HUD and Developer captures keep the same glyph stream.
  phone: '8128707ca120d40d417e1dc23052881fa8c70ae92f494e74b853c61b57a29e18',
  hud: 'ff6e38df47967bae27d0313917d44c7cafdc844d83782f46d48d825017da1410'
}
const reference = {
  phone: { captures: 50, sprites: 16173, glyphs: 13101, peak: 465,
    hash: '14a1b3066fab13a58303b3594714be9bb8c6f200017c9404ed48b2a2273f77b3' },
  hud: { captures: 59, sprites: 3948, glyphs: 3613, peak: 153,
    hash: '9dbc93037953c352613b5c951f48e56ea040f27d2cdbc3eae86f29538fb51cb1' }
}

function capture(mode, flags = []) {
  const stream = execFileSync(process.execPath, ['tests/run.mjs', '--'+mode+'-sprites', ...flags],
    { encoding: 'utf8', maxBuffer: 16*1024*1024 })
  const frames = new Map(), counts = {}, sprites = []
  let tag, variant = 0
  for (const line of stream.split(/\r?\n/)) {
    const [op, id, key, ...v] = line.split(' ')
    if (op !== 'SPRITE' && op !== 'TEXT') continue
    // short, long and stress each repeat as "check" at three more resolutions.
    // Each begins with the full offer panel at the timer atlas origin.
    if (id !== 'check') {
      tag = id
      variant = 0
    } else if (op === 'SPRITE' && key === 'rdyeme_timer' && v[8] === '0' && v[9] === '0') {
      tag = tag.split('#')[0] + '#' + (++variant)
    }
    if (!frames.has(tag)) frames.set(tag, { rows: [], counts: {}, total: 0 })
    const frame = frames.get(tag)
    frame.rows.push({ line, texture: op === 'SPRITE' ? key : null, tint: v.slice(4,8).join(' ') })
    if (op === 'SPRITE') {
      sprites.push(line)
      counts[key] = (counts[key] ?? 0) + 1
      frame.counts[key] = (frame.counts[key] ?? 0) + 1
      frame.total++
    }
  }
  const peak = Math.max(...Array.from(frames.values(), f => f.total))
  const summary = { captures: frames.size, sprites: sprites.length, glyphs: counts[glyph], peak,
    hash: createHash('sha256').update(sprites.join('\n')).digest('hex') }
  return { frames, counts, summary }
}

function compare(tag, before, after) {
  // Draw.line emits its TEXT record immediately after its sprites. Walk in order
  // so identical words and adjacent runs of the same colour remain distinct.
  let j = 0
  for (let i = 0; i < after.length; i++) {
    const row = after[i]
    if (row.texture !== label) {
      assert.equal(row.line, before[j++]?.line, tag+' changed draw at row '+i)
      continue
    }
    const start = j
    while (before[j]?.texture === glyph) {
      assert.equal(row.tint, before[j++].tint, tag+' changed colour or opacity')
    }
    assert.ok(j-start > 1 && before[j]?.texture === null && after[i+1]?.texture === null,
      tag+' expected one mask for one complete glyph run at row '+i)
    assert.notEqual(before[start-1]?.texture, glyph, tag+' partially replaced glyph run')
  }
  assert.equal(j, before.length, tag+' dropped draw calls')
}

for (const mode of Object.keys(reference)) {
  const original = capture(mode, baseline ? [] : ['--no-labels'])
  const audited = mode === 'phone' && !baseline
    ? capture(mode, ['--no-labels','--reference-geometry']) : original
  const expected = { ...reference[mode] }
  if (!baseline && mode==='phone') Object.assign(expected, {
    sprites: 16314, glyphs: 13147, peak: 470,
    hash: 'db84288de6301742ecba3b0d0522b6653b3cecf7d1944c2f99a5291431fcde11'
  })
  if (!baseline && mode==='hud') Object.assign(expected, {
    sprites: 3950, glyphs: 3615,
    hash: '4a55c272e7e94366969de633f41f80ff5d56acd4edead8695fa1aefc1ed7a68e'
  })
  assert.deepEqual(audited.summary, expected, mode+' reference geometry drifted')
  if (audited !== original) {
    // The same round texture now covers the full 36px disk in one submission.
    // Reference mode intercepts only those exact calls and draws their quadrants.
    for (const [id, frame] of original.frames) {
      const points = id === '48' ? 4 : id === '49' ? 6 : 0
      const circles = frame.rows.filter(({line}) => {
        const [, , key, x, , w, h, , , , , ...uv] = line.split(' ')
        return key === 'rdyeme_round' && +x === 85/690 && +w === 36/690 && +h === 36/1206
          && uv.join(' ') === '0 0 1 1'
      })
      assert.equal(circles.length, points, 'route markers on '+id)
      assert.equal(audited.frames.get(id).total-frame.total, 3*points)
    }
  }
  const current = baseline ? original : capture(mode)
  assert.deepEqual([...current.frames.keys()], [...original.frames.keys()], mode+' capture order')
  if (!baseline) assert.equal(current.summary.hash, optimized[mode], mode+' optimized sprite stream')
  let bars = 0
  console.log(mode, 'capture before after saved | per-texture before/after')
  for (const [tag, a] of audited.frames) {
    const b = current.frames.get(tag)
    if (!baseline) compare(mode+' '+tag, original.frames.get(tag).rows, b.rows)
    if (mode === 'phone') {
      const tabs = []
      b.rows.forEach(({ line }, i) => {
        const match = line.match(/^TEXT \d+ \S+ 1183 .* semibold center (Home|Ride Types|Activity|Career)$/)
        if (!match) return
        tabs.push(match[1])
        assert.equal(b.rows[i-1]?.texture, baseline ? glyph : label, tag+' navigation '+match[1])
      })
      if (tabs.length) {
        assert.deepEqual(tabs, ['Home', 'Ride Types', 'Activity', 'Career'])
        bars++
      }
    }
    assert.ok(b.total < (mode === 'phone' ? 480 : 154), tag+' exceeded sprite budget')
    const keys = new Set([...Object.keys(a.counts), ...Object.keys(b.counts)])
    const byTexture = [...keys].map(k => k.replace('rdyeme_', '')+'='+(a.counts[k] ?? 0)+'/'+(b.counts[k] ?? 0))
    console.log(mode, tag, a.total, b.total, a.total-b.total, '|', ...byTexture)
  }
  if (mode === 'phone') assert.equal(bars, 39, 'navigation bar coverage')
  for (const [name, data] of baseline ? [['baseline', original]] : [['audit', audited], ['fallback', original], ['optimized', current]]) {
    const { captures, sprites, peak } = data.summary
    console.log(mode, name, captures, 'captures', sprites, 'sprites, mean', (sprites/captures).toFixed(2),
      'peak', peak, JSON.stringify(data.counts))
  }
}

// Reject extra or missing text except for the three explicit header substitutes.
function withoutHeaderArt(frame) {
  const lines = frame.rows.filter(r=>!r.texture).map(r=>r.line)
  const extra = line => ['RydeME Partner','News','Setup'].includes(line.split(' ').slice(12).join(' '))
  assert.deepEqual(lines.filter(extra).map(line=>line.split(' ').slice(12).join(' ')), ['RydeME Partner','News','Setup'])
  return lines.filter(line=>!extra(line))
}

// Separate workspace captures keep the original 50 phone scenes comparable.
if (!baseline) {
  const plain = capture('phone', ['--developer-sprites', '--no-labels'])
  const tools = capture('phone', ['--developer-sprites'])
  assert.deepEqual([...tools.frames.keys()], Array.from({length:25}, (_,i)=>String(i+52)))
  assert.deepEqual([...plain.frames.keys()], [...tools.frames.keys()])
  assert.equal(plain.summary.hash, '6758c9325eea18e416888f3bcf60498be8ada5c7b472077678416dadca02c3ff')
  assert.equal(tools.summary.hash, '2da8c642514093ed01dbf13ee9a10b74c3c46f2d70c2908c4fb1425b89852e95')
  const missing = capture('phone', ['--developer-sprites','--no-labels','--missing-menu'])
  assert.equal(missing.summary.hash, 'cdf76f0286c117777d638c01e835916a5d3e2927ea6a5ea6b550985f53c2ae7b')
  assert.ok(!missing.counts.rdyeme_menu && !missing.counts[label] && missing.summary.peak < 480)
  const text = frame => frame.rows.filter(r=>!r.texture).map(r=>r.line)
  for (const [tag, frame] of tools.frames) {
    const fallback = plain.frames.get(tag)
    assert.deepEqual(withoutHeaderArt(missing.frames.get(tag)), text(fallback), 'missing artwork text '+tag)
    compare('developer '+tag, fallback.rows, frame.rows)
    assert.ok(frame.total < 480 && fallback.total < 480 && frame.total < fallback.total, tag+' Developer budget')
  }
  for (const {summary,counts} of [missing,plain,tools]) {
    console.log('Developer',summary.captures,'captures',summary.sprites,'sprites, mean',
      (summary.sprites/summary.captures).toFixed(2),'peak',summary.peak,JSON.stringify(counts))
  }
}

// Measure Overview separately from the two Runtime shortcut states.
if (!baseline) {
  const home = (...options) => capture('phone', ['--landing-sprites', ...options])
  const rendered = home(), plain = home('--no-labels'), missing = home('--no-labels','--missing-menu')
  assert.equal(rendered.summary.hash, 'a82bcd4b7d4db903e02430da6ab326ee3f284e8cf41d320a079ccf2c66cb63b4')
  assert.equal(plain.summary.hash, 'ea0ee43cedbe956fd9e348d987cd266b3d262e45521fc95be39b6e8207e30fb6')
  assert.equal(missing.summary.hash, '0ca1a642030e4991a6aa1a872368c2eb9468adf796e554df803d7e39c462410f')
  assert.ok(!missing.counts.rdyeme_menu && !missing.counts[label])
  const words = frame => frame.rows.filter(r=>!r.texture).map(r=>r.line.split(' ').slice(12).join(' '))
  for (const [name, data] of [['optimized',rendered], ['fallback',plain], ['missing',missing]]) {
    assert.equal(data.frames.size,34)
    // Guard RGB separately from the stream pins. The menu rows are coloured,
    // whereas the solid fallback is a white pixel. Both keep full opacity.
    function surface(id, top, height, tint, flat) {
      const bare = data === missing
      const rows = data.frames.get(String(id)).rows.filter(({texture,line}) => {
        if (texture !== (bare ? 'rdyeme_px' : 'rdyeme_menu')) return false
        const [, , , x, y, , h] = line.split(' ')
        return +x === 0.5 && +y === (top+height/2)/1206 && +h === height/1206
      })
      assert.deepEqual(rows.map(r=>r.tint), [(bare ? flat : tint)+' 255'], name+' surface '+id+' at '+top)
    }
    surface(107,262,78,'20 22 32','2 2 4') // identity
    surface(107,354,180,'29 22 40','3 2 5') // dispatch
    surface(107,475,48,'49 44 64','5 4 8') // idle
    surface(106,475,48,'29 37 34','16 7 31') // start
    surface(88,475,48,'20 22 24','2 2 3') // blocked
    assert.ok(words(data.frames.get('108')).includes('RydeVans only'))
    surface(108,819,55,'78 47 102','11 5 18') // selected shortcut
    assert.equal(data.frames.get('103').counts.rdyeme_cjk,3)
    assert.ok(words(data.frames.get('94')).includes('Get in the driver seat'))
    assert.ok(words(data.frames.get('109')).includes('Currently unavailable'))
    assert.ok(words(data.frames.get('110')).includes('Drive to Very long city boulevard'))
    for (const frame of data.frames.values()) {
      const captions = words(frame)
      for (const tab of ['Overview','Scenario','Driver','Runtime','Home','Ride Types','Activity','Career'])
        assert.ok(captions.includes(tab), name+' missing tab '+tab)
      assert.ok(!captions.includes('Developer tools'))
    }
    const pages = [...data.frames].filter(([id])=>id!=='81' && id!=='87')
    const sum = pages.reduce((n,[,frame])=>n+frame.total,0)
    const textures = {}
    for (const [,page] of pages) for (const [key,n] of Object.entries(page.counts))
      textures[key] = (textures[key] ?? 0) + n
    console.log('Landing',name,pages.length,'captures',sum,'sprites, mean',(sum/pages.length).toFixed(2),
      'peak',Math.max(...pages.map(([,frame])=>frame.total)),JSON.stringify(textures))
  }
  for (const [id, frame] of rendered.frames) {
    const fallback = plain.frames.get(id), bare = missing.frames.get(id)
    compare('Home '+id, fallback.rows, frame.rows)
    assert.ok(frame.total < fallback.total && fallback.total < 480 && bare.total < 480, 'Home budget '+id)
    assert.deepEqual(withoutHeaderArt(bare),fallback.rows.filter(r=>!r.texture).map(r=>r.line),'missing menu text '+id)
    console.log('Home',id,frame.total,fallback.total,bare.total)
  }
}

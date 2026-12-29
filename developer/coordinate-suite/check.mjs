import fs from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath,pathToFileURL} from 'node:url'
import {createRequire} from 'node:module'
import {overlay} from './overlay.mjs'
import {modules} from '../../rydeme-partner/tests/modules.mjs'
const shared = fileURLToPath(new URL('../../rydeme-partner/',import.meta.url))
const {LuauState} = await import(pathToFileURL(createRequire(shared+'package.json').resolve('luau-web')))
process.chdir(shared)
const read = f => fs.readFileSync(f,'utf8')
const own = f => read('../developer/coordinate-suite/'+f)
const live = (process.argv.slice(2).find(x=>!x.startsWith('--')) || 'L:/VODKA')+'/scripts/'
const installed = f => read(live+f.replace('scripts/','').replace('rydeme/lib/','lib/rydeme/'))
const git=(...args)=>execFileSync('git',args,{encoding:'utf8',maxBuffer:8e6})
const dev1='9fb2af8f9cd721d74b3bba5ff898199624816d06'
const changes=new Set(git('diff','--relative','--name-only',dev1,'--','scripts/').trim().split(/\r?\n/))
const previous=f=>!fs.existsSync(f) || changes.has(f) ? git('show',dev1+':rydeme-partner/'+f) : read(f)
for (const [label,load] of [['checkout',read],['installed',installed],['dev.1',previous]]) {
  const files = modules()
  // The historical entry and pre-0.7.1 installations predate the optional map.
  // A candidate importing it must always supply the actual module.
  if(label==='dev.1' || (label==='installed' && !process.argv.includes('--verify-live')
      && !installed('scripts/rdyeme_partner.luau').includes('rydeme/locations/demand_map'))) {
    files.delete('rydeme/locations/demand_map')
  }
  if(label==='dev.1') files.set('rydeme/locations/survey','scripts/rydeme/lib/locations/survey.luau')
  files.set('rdyeme_partner','scripts/rdyeme_partner.luau')
  let code = `local vise,loaders,loaded={},{},{}
local function require(k)
    if loaded[k]==nil then loaded[k]=assert(loaders[k],k)() end
    return loaded[k]
end
local experiment,firstUse,freshProfile=true,false,false
`
  const add=(k,s)=>{code+='loaders['+JSON.stringify(k)+']=function()\n'+s+'\nend\n'}
  for (const [k,f] of files) {
    if(label==='installed' && !fs.existsSync(live+f.replace('scripts/','').replace('rydeme/lib/','lib/rydeme/'))) {
      throw Error(f)
    }
    const src=load(f)
    if(label==='installed' && process.argv.includes('--verify-live') && k==='rdyeme_partner'
        && src.replaceAll('\r\n','\n')!==overlay(read(f)).replaceAll('\r\n','\n')) {
      throw Error('Installed Partner entry differs from the expected local overlay')
    }
    add(k,k==='rdyeme_partner' && !src.includes('require("coordinate_test")') ? overlay(src) : src)
  }
  for (const f of fs.readdirSync(live+'lib').filter(x=>/^(ui_kit.*|menu_bridge)\.luau$/.test(x))) add(f.slice(0,-5),read(live+'lib/'+f))
  add('travel_helpers',read(live+'lib/vise_helpers.luau'))
  for (const k of ['coordinate_travel','coordinate_locations','coordinate_booking','coordinate_test','rydeme_coordinates']) {
    const path=live+(k==='rydeme_coordinates'?'':'lib/')+k+'.luau'
    const source=label==='installed' && process.argv.includes('--verify-live') ? read(path) : own(k+'.luau')
    if(source!==own(k+'.luau')) throw Error('Add-on drift: '+path)
    // Observe strings before the Inter renderer splits them into glyph sprites.
    add(k,k==='rydeme_coordinates' ? source.replace('local function writeText(text,x,y,o)',
      'local function writeText(text,x,y,o) if vise.observe then vise.observe(text) end') : source)
  }
  // Real VISE menu bridge and UI kit. Reuse the shared synthetic Shuttle world,
  // including actual navigation, manager, walk, seat, ownership and exit code.
  const world=read('tests/world.luau').replace(/local Pick=stub[\s\S]*?loaded\["rydeme\/locations\/pick"\]=Pick/,'')
      .replace('local Ride=require','local chooseRoad=Pick.choose_tick\nlocal Ride=require')
  const vans=read('tests/vans061.luau').split('check(V.enabled(),"van filter")')[0]
  if(process.argv.includes('--bookings')) {
    if(label!=='checkout') continue
    const host=read('tests/vans061.luau')
    code+=['do local c=require("rydeme/core/config") c.wardrobePilot=false c.wardrobeTest34=false c.wardrobeExpansion="" end',read('tests/mock.luau'),
      'local api={} vise.exports={provide=function(k,v) api[k]=v end,call=function(k,...) return assert(api[k],k)(...) end} vise.gameui.mission_flag=function() return false end',
      read('tests/context/roads.luau'),world,read('tests/passengers.luau'),vans,
      own('check.luau').split('local beforeWrites')[0],
      host.slice(host.indexOf('local function waitFor('),host.indexOf('-- Let the shared online dispatcher')),
      own('booking_check.luau')].join('\n')
    const vm=await LuauState.createAsync()
    try { await vm.loadstring(code,'booking',true)() }
    catch(e) {
      const n=Number(String(e).match(/\]:(\d+):/)?.[1])
      if(n) console.error(code.split('\n').slice(n-2,n+1).join('\n'))
      throw e
    } finally { vm.destroy() }
    continue
  }
  const base=code
  for (const strict of [false,true]) {
    code=base+[
      strict ? '' : 'do local c=require("rydeme/core/config") c.wardrobePilot=false c.wardrobeTest34=false c.wardrobeExpansion="" end',
      read('tests/mock.luau'),
      'local api={} vise.exports={provide=function(k,v) api[k]=v end,call=function(k,...) return assert(api[k],k)(...) end} vise.gameui.mission_flag=function() return false end',
      read('tests/context/roads.luau'),world,read('tests/passengers.luau'),vans,
      strict ? own('check.luau').split('local beforeWrites')[0] +
        '\ndo\nlocal originalCoords=loaded.vise_helpers.entity_coords\n'+
        read('tests/wardrobe.luau').split('local function job()')[0] +
        own('strict.luau')+'\nend' : own('check.luau').replace('-- travel fixture',own('travel_check.luau'))
    ].join('\n')
    const vm=await LuauState.createAsync()
    try {
      const [json] = await vm.loadstring(code,label,true)()
      if(strict) {console.log(label,json); continue}
      const row=JSON.parse(json)
      if(row.name!=='River Hotel'||row.count!==5||row.category!=='Hotel'||row.tests.seated!==5||row.tests.board!=='passed') throw Error(json)
      console.log(label,'passed',json)
    } catch(error) {
      const line=Number(String(error).match(/\]:(\d+):/)?.[1])
      if(line) console.error(code.split('\n').slice(line-2,line+1).join('\n'))
      throw error
    } finally {vm.destroy()}
  }
}

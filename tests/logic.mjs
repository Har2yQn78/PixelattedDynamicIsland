import assert from "node:assert/strict"
import {readFileSync} from "node:fs"
import vm from "node:vm"
import * as source from '../src/logic.ts'
const generated = {}
vm.runInNewContext(readFileSync('ui/Logic.js','utf8').replace('.pragma library',''),generated)
for(const api of [source,generated]){
  assert.equal(api.activity({approval:true,alarm:true,playing:true}),'Agents')
  assert.equal(api.activity({alarm:true,busy:true}),'Watch')
  assert.equal(api.activity({track:true,busy:true}),'Music')
  assert.equal(api.activity({playing:true,timer:true}),'Music')
  assert.equal(api.activity({}),'Keep')
  assert.equal(api.nameOf('  Ser Harry  '),'Ser Harry')
  assert.equal(api.nameOf('   '),'Knight')
  assert.equal(api.duration(126),'2:06')
  assert.equal(api.loopStart(16,3,16),3)
  assert.equal(api.loopStart(15,3,16),-1)
  assert.equal(api.loopStart(16,-1,-1),-1)
  for(const edge of ['left','right','top','bottom']) assert.equal(api.placement(edge),edge)
  assert.equal(api.placement('invalid'),'top')
  for(const corner of ['top-left','top-right','bottom-left','bottom-right'])
    assert.equal(api.placement(corner),corner.split('-')[0])
  for (const id of ['legion','frost','grove','iris']) {
    const colors = api.theme(id)
    assert.equal(colors.suffix,id === 'legion' ? '' : '-'+id)
    for (const asset of ['knight','keep']) readFileSync('assets/'+asset+colors.suffix+'.png')
  }
  assert.equal(api.theme('invalid').suffix,'')
  assert.equal(api.minimal(true,false,false,false),true)
  for(const state of [[false,false,false,false],[true,true,false,false],[true,false,true,false],[true,false,false,true]])
    assert.equal(api.minimal(...state),false)
}
console.log("Source and generated logic passed")

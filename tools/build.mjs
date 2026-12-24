import {stripTypeScriptTypes} from 'node:module'
import {readFileSync,writeFileSync} from 'node:fs'
const source = readFileSync('src/logic.ts','utf8')
const result = stripTypeScriptTypes(source).replace(/^export /gm,'').replace(/^ +$/gm,'').trim()
writeFileSync('ui/Logic.js','// Generated from src/logic.ts\n.pragma library\n'+result+'\n')

// Packs the engine, lettering and fonts into one playable page. Run: node build_preview.js
const fs=require('fs'),b=n=>fs.readFileSync(`../../Somewhere/Resources/Fonts/Inter-${n}.ttf`).toString('base64')
const V={INTER400:b('Regular'),INTER500:b('Medium'),TYPE:fs.readFileSync('letterforms.json','utf8').trim(),ENGINE:fs.readFileSync('fall.js','utf8')}
fs.writeFileSync('empty-state-animation.html',fs.readFileSync('preview.template.html','utf8').replace(/\{\{(\w+)\}\}/g,(_,k)=>V[k]))

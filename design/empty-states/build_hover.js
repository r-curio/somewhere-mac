// Packs the hover version into one playable page. Run: node build_hover.js
const fs=require('fs'),b=n=>fs.readFileSync(`../../Somewhere/Resources/Fonts/Inter-${n}.ttf`).toString('base64')
const V={INTER400:b('Regular'),INTER500:b('Medium'),TYPE:fs.readFileSync('letterforms.json','utf8').trim(),ENGINE:fs.readFileSync('fall.js','utf8')+fs.readFileSync('hover.js','utf8')}
fs.writeFileSync('empty-state-hover.html',fs.readFileSync('hover.template.html','utf8').replace(/\{\{(\w+)\}\}/g,(_,k)=>V[k]))

import fs from 'node:fs'
import path from 'node:path'
const originalPath=path.resolve('..','made in rool','index.html')
const originalHtml=fs.readFileSync(originalPath,'utf8')
const originalCss=[...originalHtml.matchAll(/<style[^>]*>([\s\S]*?)<\/style>/gi)].map(m=>m[1]).join('\n')
const cloneCss=fs.readFileSync(path.resolve('src','index.css'),'utf8')
const wanted=p=>/^(?:color|background(?:-color|-image)?|border(?:-(?:top|right|bottom|left)-)?color|box-shadow|--[\w-]+|padding(?:-[\w-]+)?|margin(?:-[\w-]+)?|gap|row-gap|column-gap)$/.test(p)
function parse(css){css=css.replace(/@import[^;]+;/g,'').replace(/\/\*[\s\S]*?\*\//g,'');const map=new Map();for(const match of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)){const selector=match[1].trim().replace(/\s+/g,' ').replace(/["']/g,'');if(selector.startsWith('@'))continue;const decls=new Map();for(const declaration of match[2].split(';')){const i=declaration.indexOf(':');if(i<0)continue;const prop=declaration.slice(0,i).trim().toLowerCase(),value=declaration.slice(i+1).trim().replace(/\s+/g,' ').replace(/,\s*/g,',');if(wanted(prop))decls.set(prop,value)}if(decls.size)for(const part of selector.split(','))if(!map.has(part.trim()))map.set(part.trim(),decls)}return map}
const a=parse(originalCss),b=parse(cloneCss),rows=[]
for(const selector of new Set([...a.keys(),...b.keys()])){const x=a.get(selector)||new Map(),y=b.get(selector)||new Map();for(const prop of new Set([...x.keys(),...y.keys()])){const original=x.get(prop)||'(missing)',clone=y.get(prop)||'(missing)';if(original!==clone)rows.push({selector,property:prop,original,clone})}}
console.log(`Flat CSS rules: original=${a.size}, clone=${b.size}; property differences=${rows.length}`)
for(const row of rows)console.log(`${row.selector} | ${row.property} | original: ${row.original} | clone: ${row.clone}`)

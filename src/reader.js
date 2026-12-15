import MarkdownIt from 'markdown-it'
import footnote from 'markdown-it-footnote'
import tasks from 'markdown-it-task-lists'
const math = require('@vscode/markdown-it-katex').default
import hl from 'highlight.js'
import clean from 'dompurify'

const md = new MarkdownIt({html:true,linkify:true,highlight(code,lang){
  if(lang && hl.getLanguage(lang) && code.length<80000)
    return hl.highlight(code,{language:lang,ignoreIllegals:true}).value
  return ''
}}).use(footnote).use(tasks).use(math,{trust:false,throwOnError:false,maxSize:30})

const article=document.querySelector('article')
const send=(name,value)=>window.webkit.messageHandlers[name].postMessage(value)
let active='', positions=new Map()
const slug=t=>t.trim().toLowerCase().replace(/[^\p{L}\p{M}\p{N}_\s-]/gu,'').replace(/\s/g,'-')
window.render=(source,id,labels)=>{
  if(active) positions.set(active,scrollY)
  active=id
  const html=md.render(source)
  article.innerHTML=clean.sanitize(html,{FORBID_TAGS:['style','form','video','audio','source','button','textarea','select','picture'],FORBID_ATTR:['srcset','autofocus','contenteditable','name'],ALLOW_UNKNOWN_PROTOCOLS:false})
  article.querySelectorAll('[style]').forEach(n=>{
    if(!n.closest('.katex')&&!/^text-align:(left|right|center);?$/.test(n.getAttribute('style')))n.removeAttribute('style')
  })
  article.querySelectorAll('input').forEach(n=>{n.type='checkbox';n.disabled=true})
  article.querySelectorAll('img').forEach(n=>{
    const path=n.getAttribute('src')
    if(path&&!/^(https:|data:)/i.test(path))n.src='folio-image://local/'+path.replace(/^\/+/,'')
  })
  const used=new Set()
  article.querySelectorAll('h1,h2,h3,h4,h5,h6').forEach(h=>{
    const base=slug(h.textContent)
    let s=base,i=0
    while(used.has(s))s=base+'-'+(++i)
    used.add(s); h.id=s
  })
  article.querySelectorAll('table').forEach(t=>{
    const wrapper=document.createElement('div')
    wrapper.className='table';t.replaceWith(wrapper);wrapper.append(t)
  })
  article.querySelectorAll('pre > code').forEach(c=>{
    const bar=document.createElement('div'), b=document.createElement('button')
    bar.className='bar';bar.textContent=c.className.replace(/^language-/,'')||'code'
    b.textContent=labels[0]; b.onclick=()=>{send('copyCode',c.textContent);b.textContent=labels[1];setTimeout(()=>b.textContent=labels[0],1300)}
    bar.append(b);c.before(bar)
  })
  article.querySelectorAll('blockquote > p:first-child').forEach(p=>{
    const m=p.textContent.match(/^\[!(NOTE|TIP|WARNING|CAUTION|IMPORTANT)\]/i)
    if(m){p.parentElement.className=m[1].toLowerCase();p.innerHTML=p.innerHTML.replace(m[0],'<strong>'+m[1]+'</strong><br>')}
  })
  scrollTo(0,positions.get(id)||0)
  return [article.querySelectorAll('table').length,article.querySelectorAll('pre code span').length,article.querySelectorAll('.katex').length]
}
document.addEventListener('click',e=>{
  const a=e.target.closest('a')
  if(!a)return
  e.preventDefault()
  const path=a.getAttribute('href')||''
  if(path.startsWith('#'))document.getElementById(decodeURIComponent(path.slice(1)))?.scrollIntoView()
  else if(e.isTrusted)send('link',path)
})

const headings = () => [...article.querySelectorAll('h1,h2,h3,h4,h5,h6')]
window.outline = (source, cursor) => {
  if (source == null) {
    return headings().map((h,index) => ({
      title:h.textContent, level:Number(h.tagName[1]), target:index,
      passed:h.getBoundingClientRect().top <= 24
    }))
  }
  const lines = [0]
  for (const m of source.matchAll(/\r\n?|\n/g)) lines.push(m.index + m[0].length)
  const tokens = md.parse(source,{})
  const items = []
  tokens.forEach((token,index)=>{
    if(token.type !== 'heading_open' || !token.map) return
    const target = lines[token.map[0]]
    const title = tokens[index+1].children.filter(t=>t.type !== 'html_inline').map(t=>t.content).join('')
    items.push({title,level:Number(token.tag[1]),target,passed:target<=cursor})
  })
  return items
}
window.jumpTo = index => {
  if(index < 0) return scrollTo(0,0)
  const h = headings()[index]
  if(!h) return
  for(let p=h.parentElement;p;p=p.parentElement) if(p.tagName==='DETAILS')p.open=true
  h.scrollIntoView()
}

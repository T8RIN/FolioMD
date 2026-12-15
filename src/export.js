import {parser, Table} from '@lezer/markdown'

const markdown = parser.configure(Table)

export function imageRanges(source, unescape) {
  const images = [], references = new Map()
  const text = node => source.slice(node.from, node.to)
  const key = label => label.trim().replace(/\s+/g, ' ').toUpperCase()
  const tree = markdown.parse(source)
  tree.iterate({enter(node) {
    if (node.name !== 'LinkReference') return
    const label = key(text(node.node.getChild('LinkLabel')).slice(1,-1))
    if (!references.has(label)) references.set(label, node.node)
  }})

  function add(from, to, url, prefix='', suffix='') {
    const path = unescape(url)
    if (!path || /^(?:[a-z][a-z0-9+.-]*:|\/\/|#)/i.test(path)) return
    images.push({from, to, path, prefix, suffix})
  }

  tree.iterate({enter(cursor) {
    const node = cursor.node
    if (node.name === 'Image') {
      const url = node.getChild('URL')
      if (url) {
        add(url.from, url.to, text(url).replace(/^<|>$/g,''))
      } else {
        const label = node.getChild('LinkLabel')
        const end = label ? label.from : node.to
        const id = label && text(label) !== '[]' ? text(label).slice(1,-1) : source.slice(node.from+2,end-1)
        const ref = references.get(key(id))
        const target = ref?.getChild('URL')
        const title = ref?.getChild('LinkTitle')
        if (target) add(end, node.to, text(target).replace(/^<|>$/g,''), '(', title ? ' '+text(title)+')' : ')')
      }
      return false
    }
    if (node.name === 'HTMLTag' || node.name === 'HTMLBlock') {
      for (const tag of text(node).matchAll(/<!--[\s\S]*?-->|<img\b(?:[^"'>]|"[^"]*"|'[^']*')*>/gi)) {
        if (tag[0].startsWith('<!--')) continue
        for (const attr of tag[0].matchAll(/"[^"]*"|'[^']*'|\ssrc\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))/gi)) {
          const value = attr[1] ?? attr[2] ?? attr[3]
          if (!value) continue
          const end = node.from + tag.index + attr.index + attr[0].length - (attr[3] ? 0 : 1)
          add(end-value.length, end, value)
        }
      }
    }
  }})
  return images
}

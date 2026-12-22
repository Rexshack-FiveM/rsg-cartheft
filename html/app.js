// The buyer's list of cars, and the panel while an order is open.
const root = document.getElementById('app')
const side = document.getElementById('panel')
const S = { labels: {}, data: null, busy: false }

const t = (key, ...args) => {
  let text = S.labels[key] ?? key
  for (const a of args) text = text.replace('%s', () => a)
  return text
}
const money = n => '$' + Number(n || 0).toLocaleString()

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null) continue
    if (k === 'class') el.className = v
    else if (k === 'text') el.textContent = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids) if (kid) el.append(kid)
  return el
}

function closeIcon() {
  const ns = 'http://www.w3.org/2000/svg'
  const svg = document.createElementNS(ns, 'svg')
  for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', width: 18, height: 18, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.8, 'stroke-linecap': 'round', 'aria-hidden': 'true' })) svg.setAttribute(k, v)
  const path = document.createElementNS(ns, 'path')
  path.setAttribute('d', 'M6 6l12 12M18 6L6 18')
  svg.append(path)
  return svg
}

async function post(name, body = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(body) })
    return (await res.json()) || {}
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}
const close = () => post('close')

function toast(text) {
  root.querySelectorAll('.toast').forEach(e => e.remove())
  const node = h('div', { class: 'toast', text: '✕ ' + text, role: 'alert' })
  root.querySelector('.win')?.append(node)
  setTimeout(() => node.remove(), 3200)
}

async function ask(name, body) {
  if (S.busy) return
  S.busy = true
  const res = await post(name, body)
  S.busy = false
  if (res.ok || root.hidden) return
  if (res.data) { S.data = res.data; draw() }
  toast(t(res.err || 'err_generic', res.arg))
}

function card(c, ...kids) {
  const img = c.image && h('img', { src: c.image, alt: '', onerror: e => e.target.remove() })
  return h('section', { class: 'box' },
    h('div', { class: 'top' }, img,
      h('div', { class: 'what' }, h('b', { text: c.name }), h('span', { text: c.place }), c.kind === 'premium' && h('span', { class: 'tag', text: '★ ' + t('premium') })),
      h('div', { class: 'pay', text: money(c.pay) })),
    ...kids)
}

function offer(c, i) {
  const wait = S.data.wait
  const label = c.need ? t('need_level', c.need) : wait > 0 ? t('wait', wait) : t('take')
  return card(c, h('button', { class: 'primary', text: label, disabled: !!c.need || wait > 0, onclick: () => ask('take', { list: S.data.list, index: i + 1 }) }))
}

function draw() {
  const d = S.data
  const cars = Array.isArray(d.cars) ? d.cars : []
  const body = d.order
    ? [h('div', { class: 'note', text: t('order_open') }), card(d.order, h('button', { text: t('drop'), onclick: () => ask('cancel') }))]
    : cars.length
      ? [h('div', { class: 'note', text: t('intro') }), ...cars.map(offer), h('div', { class: 'muted', text: t('new_list', Math.max(1, Math.ceil(d.left / 60))) })]
      : [h('div', { class: 'note', text: t('list_empty') })]
  root.replaceChildren(h('div', { class: 'win', role: 'dialog', 'aria-label': t('title') },
    h('header', {}, h('h1', { text: t('title') }), h('button', { class: 'x', title: t('close'), 'aria-label': t('close'), onclick: close }, closeIcon())),
    h('div', { class: 'body' }, ...body)))
}

function panel(d) {
  side.className = ['right', 'left', 'top-left', 'top'].includes(d.position) ? d.position : 'right'
  side.replaceChildren(h('h2', { text: d.title }), h('div', { class: 'status', text: d.status }),
    ...d.rows.map(([label, value]) => h('div', { class: 'mrow' }, h('span', { text: label }), h('b', { text: value }))))
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hide') side.hidden = true
  if (data.action === 'panel') { panel(data); side.hidden = false }
  if (data.action === 'close') { root.hidden = true; root.replaceChildren() }
  if (data.action === 'open') { S.labels = data.labels; S.busy = false; S.data = data.data; draw(); root.hidden = false }
})
window.addEventListener('keydown', e => { if (e.key === 'Escape' && !root.hidden) close() })

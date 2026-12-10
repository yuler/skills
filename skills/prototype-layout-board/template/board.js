// Canvas shell, from prototype-layout-board v1. Project code lives in screens.js / screens.css.
// Renders window.ROWS × window.VARIANTS as a grid on one infinite canvas.
// Mouse: drag to pan (Space + drag anywhere) · wheel to scroll · ⌘/Ctrl + wheel or pinch to zoom.
// Touch: one finger pans, two fingers pinch-zoom and pan, tap a pin for its note.
// Keys: F fit · 0 100% · N inline notes · T light/dark · ? help · Esc close help.
// Selectable text: column heads, row labels, `.code` and `.note` blocks; everything else pans.
// Any element with `data-note` is a focusable annotation pin: click or Tab to it to show its note in a popup.
(function () {
  const MIN_ZOOM = 0.1
  const MAX_ZOOM = 3
  const TEXT_AREAS = '.col-head, .row-label, .code, .note, [data-note], #note-pop'
  const IS_MAC = /Mac|iPhone|iPad/.test(navigator.userAgentData?.platform || navigator.platform)
  const MODE_KEY = `layout-board-mode:${location.pathname}`
  const INLINE_KEY = `layout-board-inline:${location.pathname}`

  const canvasEl = document.getElementById('canvas')
  const boardEl = document.getElementById('board')
  const toolbarEl = document.getElementById('toolbar')
  const zoomLabelEl = document.getElementById('zoom-label')
  const modeBtnEl = document.getElementById('mode-btn')
  const helpEl = document.getElementById('help')
  const view = { x: 0, y: 0, z: 1 }

  const notePopEl = document.createElement('div')
  notePopEl.id = 'note-pop'
  notePopEl.className = 'note-pop'
  notePopEl.hidden = true
  notePopEl.tabIndex = -1
  notePopEl.setAttribute('role', 'tooltip')
  document.body.appendChild(notePopEl)
  let notePin = null

  // ---------- board ----------
  // ROWS: [{ id, no, title, notes: [] }]
  // VARIANTS: [{ name, concept, traits: [], cls?, screens: { [row.id]: () => html } }]
  // `cls` is added to the variant's column head and cells, so screens.css can theme a whole column.
  function renderBoard() {
    const variants = window.VARIANTS
    boardEl.style.gridTemplateColumns = `240px repeat(${variants.length}, max-content)`

    const head = `<div></div>${variants.map(v => `
      <div class="col-head ${v.cls || ''}">
        <strong>${v.name}</strong>
        <p>${v.concept}</p>
        <ul>${(v.traits || []).map(t => `<li>${t}</li>`).join('')}</ul>
      </div>`).join('')}`

    const rows = window.ROWS.map(r => `
      <div class="row-label">
        <span class="row-no">${r.no}</span>
        <strong>${r.title}</strong>
        <ul>${(r.notes || []).map(n => `<li>${n}</li>`).join('')}</ul>
      </div>
      ${variants.map(v => `<div class="cell ${v.cls || ''}">${v.screens[r.id]?.() ?? ''}</div>`).join('')}`).join('')

    boardEl.innerHTML = head + rows
    boardEl.querySelectorAll('[data-note]').forEach((el) => {
      el.tabIndex = 0
      el.setAttribute('role', 'button')
      el.setAttribute('aria-label', `${el.textContent.trim()} ${el.dataset.note}`)
    })
  }

  // ---------- annotation popup ----------
  function placeNote() {
    if (!notePin)
      return
    const r = notePin.getBoundingClientRect()
    const w = notePopEl.offsetWidth
    const h = notePopEl.offsetHeight
    const left = Math.max(8, Math.min(innerWidth - w - 8, r.left + r.width / 2 - w / 2))
    const below = r.bottom + 8 + h <= innerHeight - 8
    notePopEl.style.left = `${left}px`
    notePopEl.style.top = `${below ? r.bottom + 8 : r.top - h - 8}px`
  }

  function showNote(pin) {
    notePin?.classList.remove('on')
    notePin = pin
    pin.classList.add('on')
    notePopEl.innerHTML = `<span class="note-no">${pin.textContent.trim()}</span><span>${pin.dataset.note}</span>`
    notePopEl.hidden = false
    placeNote()
  }

  function hideNote() {
    notePin?.classList.remove('on')
    notePin = null
    notePopEl.hidden = true
  }

  const onPin = (e) => {
    if (document.body.classList.contains('inline-notes'))
      return
    const pin = e.target.closest('[data-note]')
    if (pin)
      showNote(pin)
  }
  boardEl.addEventListener('focusin', onPin)
  boardEl.addEventListener('click', onPin)
  // Keep the popup open while its text is being selected; close when focus leaves both.
  document.addEventListener('focusout', (e) => {
    const next = e.relatedTarget
    if (notePin && !next?.closest?.('[data-note], #note-pop'))
      hideNote()
  })
  document.addEventListener('pointerdown', (e) => {
    if (notePin && !e.target.closest('[data-note], #note-pop'))
      hideNote()
  })

  // ---------- view ----------
  function apply() {
    boardEl.style.transform = `translate(${view.x}px, ${view.y}px) scale(${view.z})`
    zoomLabelEl.textContent = `${Math.round(view.z * 100)}%`
    placeNote()
  }

  function fit() {
    const pad = 40
    const w = boardEl.offsetWidth
    const h = boardEl.offsetHeight
    const z = Math.min((canvasEl.clientWidth - pad * 2) / w, (canvasEl.clientHeight - pad * 2) / h)
    view.z = Math.max(MIN_ZOOM, Math.min(1, z))
    view.x = (canvasEl.clientWidth - w * view.z) / 2
    view.y = (canvasEl.clientHeight - h * view.z) / 2
    apply()
  }

  function zoomAt(clientX, clientY, factor) {
    const rect = canvasEl.getBoundingClientRect()
    const px = clientX - rect.left
    const py = clientY - rect.top
    const z = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, view.z * factor))
    view.x = px - ((px - view.x) * z) / view.z
    view.y = py - ((py - view.y) * z) / view.z
    view.z = z
    apply()
  }

  function zoomCenter(factor) {
    const rect = canvasEl.getBoundingClientRect()
    zoomAt(rect.left + rect.width / 2, rect.top + rect.height / 2, factor)
  }

  canvasEl.addEventListener('wheel', (e) => {
    e.preventDefault()
    if (e.ctrlKey || e.metaKey) {
      // Trackpad pinch arrives as ctrl + wheel with small deltas; clamp each event to ±8%.
      const step = Math.max(-0.08, Math.min(0.08, -e.deltaY * 0.002))
      zoomAt(e.clientX, e.clientY, 1 + step)
    }
    else {
      view.x -= e.deltaX
      view.y -= e.deltaY
      apply()
    }
  }, { passive: false })

  // ---------- pan + pinch ----------
  // Mouse: pans unless the press starts on selectable text (Space or middle button pans anywhere).
  // Touch / pen: one finger pans anywhere, two fingers pinch-zoom around their midpoint and pan.
  // A touch only starts panning after it moves a few px, so taps still reach pins and text.
  const TAP_SLOP = 6
  const pointers = new Map()
  let gesture = null
  let spaceHeld = false

  const pointerList = () => [...pointers.values()]

  function startGesture() {
    const list = pointerList()
    if (list.length >= 2) {
      const [a, b] = list
      const rect = canvasEl.getBoundingClientRect()
      gesture = {
        type: 'pinch',
        dist: Math.hypot(a.x - b.x, a.y - b.y) || 1,
        cx: (a.x + b.x) / 2 - rect.left,
        cy: (a.y + b.y) / 2 - rect.top,
        v: { ...view },
      }
      list.forEach(p => capture(p.id))
    }
    else if (list.length === 1) {
      const p = list[0]
      gesture = { type: 'pan', x: p.x, y: p.y, v: { ...view }, started: p.mouse }
      if (p.mouse)
        capture(p.id)
    }
    else {
      gesture = null
    }
  }

  function capture(id) {
    try {
      canvasEl.setPointerCapture(id)
    }
    catch {}
    canvasEl.classList.add('dragging')
  }

  canvasEl.addEventListener('pointerdown', (e) => {
    const mouse = e.pointerType === 'mouse'
    if (mouse) {
      const pan = e.button === 1 || (e.button === 0 && (spaceHeld || !e.target.closest(TEXT_AREAS)))
      if (!pan)
        return
      e.preventDefault()
      window.getSelection()?.removeAllRanges()
    }
    else if (pointers.size >= 2) {
      return
    }
    pointers.set(e.pointerId, { id: e.pointerId, x: e.clientX, y: e.clientY, mouse })
    startGesture()
  })

  canvasEl.addEventListener('pointermove', (e) => {
    const p = pointers.get(e.pointerId)
    if (!p || !gesture)
      return
    p.x = e.clientX
    p.y = e.clientY
    if (gesture.type === 'pan') {
      const dx = p.x - gesture.x
      const dy = p.y - gesture.y
      if (!gesture.started) {
        if (Math.hypot(dx, dy) < TAP_SLOP)
          return
        gesture.started = true
        window.getSelection()?.removeAllRanges()
        capture(p.id)
      }
      view.x = gesture.v.x + dx
      view.y = gesture.v.y + dy
    }
    else {
      const [a, b] = pointerList()
      const rect = canvasEl.getBoundingClientRect()
      const z = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, gesture.v.z * (Math.hypot(a.x - b.x, a.y - b.y) / gesture.dist)))
      const cx = (a.x + b.x) / 2 - rect.left
      const cy = (a.y + b.y) / 2 - rect.top
      // Keep the canvas point that started under the fingers' midpoint under the midpoint now.
      view.x = cx - ((gesture.cx - gesture.v.x) * z) / gesture.v.z
      view.y = cy - ((gesture.cy - gesture.v.y) * z) / gesture.v.z
      view.z = z
    }
    apply()
  })

  const endDrag = (e) => {
    if (!pointers.delete(e.pointerId))
      return
    if (!pointers.size)
      canvasEl.classList.remove('dragging')
    startGesture()
  }
  canvasEl.addEventListener('pointerup', endDrag)
  canvasEl.addEventListener('pointercancel', endDrag)

  // Rotating the phone or resizing the window changes the canvas size: re-fit.
  let lastSize = `${innerWidth}x${innerHeight}`
  window.addEventListener('resize', () => {
    const size = `${innerWidth}x${innerHeight}`
    // Ignore height-only changes (mobile URL bar showing / hiding) so the view does not jump.
    if (size === lastSize || innerWidth === Number(lastSize.split('x')[0]))
      return
    lastSize = size
    fit()
  })

  // ---------- light / dark ----------
  // `?mode=` wins, then the last choice for this board, then light.
  let mode = 'light'

  function setMode(next) {
    mode = next === 'dark' ? 'dark' : 'light'
    document.body.classList.toggle('light', mode === 'light')
    modeBtnEl.dataset.mode = mode
    modeBtnEl.title = `Switch to ${mode === 'light' ? 'dark' : 'light'} (T)`
    modeBtnEl.setAttribute('aria-label', modeBtnEl.title)
    localStorage.setItem(MODE_KEY, mode)
    const url = new URL(location.href)
    url.searchParams.set('mode', mode)
    history.replaceState(null, '', url)
  }

  const toggleMode = () => setMode(mode === 'dark' ? 'light' : 'dark')

  // ---------- inline notes ----------
  // Pins either show only their number (click for the note) or the note text inline (body.inline-notes).
  // Projects style the inline look in screens.css; board.css only supplies the text via ::after.
  const inlineBtnEl = document.getElementById('inline-btn')

  function setInline(on) {
    document.body.classList.toggle('inline-notes', on)
    inlineBtnEl.classList.toggle('on', on)
    localStorage.setItem(INLINE_KEY, on ? '1' : '0')
    const url = new URL(location.href)
    url.searchParams.set('notes', on ? 'inline' : 'pins')
    history.replaceState(null, '', url)
    hideNote()
  }

  // ---------- help ----------
  function setHelp(open) {
    helpEl.hidden = !open
    toolbarEl.querySelector('[data-act=help]').classList.toggle('on', open)
  }

  helpEl.querySelectorAll('[data-mod]').forEach((el) => {
    el.textContent = IS_MAC ? '⌘' : 'Ctrl'
  })
  helpEl.addEventListener('pointerdown', e => e.stopPropagation())
  document.addEventListener('pointerdown', (e) => {
    if (!helpEl.hidden && !e.target.closest('#help, [data-act=help]'))
      setHelp(false)
  })

  // ---------- toolbar ----------
  toolbarEl.addEventListener('pointerdown', e => e.stopPropagation())
  toolbarEl.addEventListener('click', (e) => {
    const act = e.target.closest('[data-act]')?.dataset.act
    if (act === 'out')
      zoomCenter(1 / 1.2)
    else if (act === 'in')
      zoomCenter(1.2)
    else if (act === 'fit')
      fit()
    else if (act === 'actual')
      zoomCenter(1 / view.z)
    else if (act === 'inline')
      setInline(!document.body.classList.contains('inline-notes'))
    else if (act === 'mode')
      toggleMode()
    else if (act === 'help')
      setHelp(helpEl.hidden)
  })

  // ---------- keys ----------
  window.addEventListener('keydown', (e) => {
    if (e.target.closest('input, textarea, [contenteditable]'))
      return
    if (e.code === 'Space') {
      if (!e.repeat) {
        spaceHeld = true
        canvasEl.classList.add('pan-ready')
      }
      e.preventDefault()
      return
    }
    if (e.key === 'Escape') {
      if (notePin) {
        notePin.blur()
        return hideNote()
      }
      return setHelp(false)
    }
    if (e.metaKey || e.ctrlKey || e.altKey)
      return
    if (e.key === '?')
      setHelp(helpEl.hidden)
    else if (e.key === 'f' || e.key === 'F')
      fit()
    else if (e.key === '0')
      zoomCenter(1 / view.z)
    else if (e.key === 'n' || e.key === 'N')
      setInline(!document.body.classList.contains('inline-notes'))
    else if (e.key === 't' || e.key === 'T')
      toggleMode()
  })

  window.addEventListener('keyup', (e) => {
    if (e.code === 'Space') {
      spaceHeld = false
      canvasEl.classList.remove('pan-ready')
    }
  })

  setMode(new URLSearchParams(location.search).get('mode') || localStorage.getItem(MODE_KEY) || 'light')
  renderBoard()
  const notesParam = new URLSearchParams(location.search).get('notes')
  setInline(notesParam ? notesParam === 'inline' : localStorage.getItem(INLINE_KEY) === '1')
  fit()
})()

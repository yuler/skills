// This project's prototype: replace everything below.
// Contract read by board.js:
//   window.ROWS     = [{ id, no, title, notes: [] }]                 one board row per screen (or state: 01a, 01b)
//   window.VARIANTS = [{ name, concept, traits: [], cls?, frame?, meta?, screens }]  one board column per variant / device / platform
//   Optional `frame`: 'phone' | 'tablet' | 'tablet-landscape' | 'watch' | 'desktop' | 'browser' (or call BOARD.frame(preset, html, opts)).
//   screens[row.id]() returns the HTML for that cell. Give `.code` to any text the reader should be able to copy.
// For >3 screens or multi-state screens, split into screens/<id>.js (loaded via <script src> before screens.js),
// registering window.SCREENS[row.id] = (variantId) => html, and keep this file as a thin manifest.
(function () {
  const frame = body => `<div class="frame">${body}</div>`

  window.ROWS = [
    { id: 'home', no: '01', title: 'Home', notes: ['What this screen is for'] },
  ]

  window.VARIANTS = [
    {
      name: 'A · Variant',
      concept: 'One sentence on the idea behind this column.',
      traits: ['What makes it structurally different'],
      screens: {
        home: () => frame('<div class="slot">placeholder</div>'),
      },
    },
  ]
})()

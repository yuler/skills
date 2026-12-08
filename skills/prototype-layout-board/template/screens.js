// This project's prototype: replace everything below.
// Contract read by board.js:
//   window.ROWS     = [{ id, no, title, notes: [] }]                 one board row per screen
//   window.VARIANTS = [{ name, concept, traits: [], cls?, screens }]  one board column per variant / device / platform
//   screens[row.id]() returns the HTML for that cell. Give `.code` to any text the reader should be able to copy.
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

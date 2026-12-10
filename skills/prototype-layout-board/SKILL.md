---
name: prototype-layout-board
description: >-
  Build a throwaway UI prototype as a layout board: every screen × every variant,
  device, or platform laid out side by side on one pannable, zoomable HTML canvas.
  Use when the user wants a canvas / layout-board prototype, wants to compare
  several screens across variants, devices, or platforms at once, or asks for
  prototypes for each client before building them. To flip between variants of a
  single existing page, use `prototype` instead.
---

# Prototype layout board

A **layout board** is one static HTML page: a grid on an infinite canvas where each **row** is a screen and each **column** is a variant, device, or platform. The user reads the whole product at a glance, says what to keep, and the board is redrawn round by round until each client can be built from it.

The **form** is fixed; the **content** is yours. `template/` carries the form: canvas, grid, column heads, row labels, the bottom toolbar, the help panel, light/dark. Everything inside the cells (frames, layouts, placeholders, project colours) is drawn fresh for each project.

## Steps

1. **Inventory the content.** Read the product's code and docs and list every feature and piece of content the screens must show (shortcuts, stats, lists, settings, overlays…). Send the list to the user. Done when the user has seen the inventory; every later round is checked against it so nothing silently drops.
2. **Pick rows and columns.** Rows come from the inventory, one per screen. Columns default to **3 structurally different** variants (different layout, hierarchy, primary entry point), at most 5. Colour or copy changes alone are one variant, not two. Columns can also be devices (phone / tablet) or platforms (macOS / Linux / Windows). State the plan in one line before drawing.
3. **Create the board** in the target repo at `prototypes/<name>/`:
   ```bash
   scripts/init.sh <repo>/prototypes/<name> "<Title>"
   ```
   It copies `template/` and refuses an existing directory. To change an existing board, edit it in place.
4. **Draw** in `screens.js` and `screens.css` only (see [Drawing](#drawing)). Leave `board.js` and `board.css` as shipped.
5. **Verify in a browser** (see [Verify](#verify)). Done when every frame has been seen in both modes with nothing clipped or overlapping, and every toolbar control has been clicked.
6. **Hand over** the `file://` URL and a short summary per column, then ask which columns, or which parts of which columns, to keep. Each later round: redraw, re-check against the inventory, verify again.

The board stays in the repo as the design reference the clients are built from; commit it like any other file.

## The fixed form

`board.js` reads two globals from `screens.js`:

```js
window.ROWS = [{ id, no, title, notes: [] }]
window.VARIANTS = [{ name, concept, traits: [], cls, screens: { [row.id]: () => html } }]
```

- `name`, `concept` (one sentence), `traits` (3–5 bullets) fill the column head; `no`, `title`, `notes` fill the row label.
- `cls` is optional and is added to the column head and every cell of that column, so `screens.css` can give a whole column its own variables (a platform's greys, fonts, radii).

The toolbar is `[−] zoom [+] | Fit | 100% | Notes | light/dark | help` (all icons except the zoom label; a page label appears after a page jump), in English. Controls: drag to pan, Space + drag pans anywhere, wheel scrolls, ⌘/Ctrl + wheel or pinch zooms, `↑↓←→` or `1`–`9` (multi-digit e.g. `10` with a short pause when needed) jump to a page without changing zoom (highlights the page frame and shows `02 / 04` in the toolbar), `Esc` clears focus, `+` `-` zoom, `F` fit, `0` 100%, `N` inline notes, `T` light/dark, `?` help, click a pin to unfold its note (click again or click in inline mode to copy with a toast), `Tab`/`Shift+Tab` or `[`/`]` to cycle pins within the current page to show its note, `Esc` closes the note or help. On touch screens: one finger pans, two fingers pinch-zoom (and pan), tap a pin for its note; on touch/mobile, `−`/`+` are hidden in favor of pinch-zoom and a Nav compass button toggles a floating page & pin navigator above the toolbar; the help panel shows the touch controls instead of mouse/keys. Light is the default and the mode lives in `?mode=`. Keep this set exactly; the user knows it from every other board.

**Selectable text** is limited to column heads, row labels, and elements with class `code` or `note`. Everything else is a picture: dragging on it pans. Put `class="code"` on commands, config snippets, or anything else the reader will want to copy, and `class="note"` on annotation lists and captions under a frame.

## Drawing

- **Placeholders, not mockups.** Blocks name the slot ("Instruction · multiline"), grey bars stand in for body text, and real words appear only where they carry the design (labels, shortcuts, commands). Mark changed words in bars with the accent when a diff matters.
- **Numbered annotations** (small pills: `1 indicator · next to the selection`) explain decisions inside a frame. Put the reasoning on the board, not only in chat. List the notes under the frame with `class="note"` so they can be copied, and give each pin inside the frame its note as `data-note="…"` (plain text, quotes escaped). `board.js` makes every `[data-note]` element focusable; click or `Tab` adds `.on`, and `board.css` unfolds the note text beside the pin via `[data-note]::after` with a short width/fade transition. The `Notes` toolbar toggle (`body.inline-notes`, `?notes=inline`) keeps every pin unfolded. Style the pin and its unfolded pill in `screens.css`; anchor pins near the right edge of a frame with `right:` (and `flex-direction:row-reverse`) so the text grows inward.
- **Frames are per project.** Draw the device, window, or desktop around each screen in CSS: phone bezels, macOS traffic lights, a Windows taskbar, a tiling-WM workspace. Screens that live on top of other apps (popovers, notifications, palettes) get a desktop with another app behind them.
- **Platform columns follow the platform.** Use its native structure (menu bar popover, tray flyout, tiled window), its shortcut modifier (⌘ vs Ctrl), and its fonts and greys via the column's `cls`. Keep one product accent unless the user asks otherwise.
- **Colours:** `board.css` defines neutral greys plus Apple system blue for light and dark (`--bg`, `--fg`, `--dim`, `--line`, `--fill`, `--pri`, `--acc`, …). Build on these variables so both modes work; override them in `screens.css` for a brand palette.
- **Language:** board content follows the user's language; the toolbar and help panel stay English.

## Verify

Use `agent-browser` when available, otherwise `chromium --headless --screenshot`.

- Screenshot at a viewport large enough to read the frames (e.g. 3800×4300) with `?mode=light` and `?mode=dark`, then crop and look at every frame. Fix clipped text, overlapping annotations, and blocks that run outside their frame.
- Click `−`, `+`, `Fit`, `100%`, light/dark, and help; press `F`, `0`, `T`, `?`, `Esc`; read `#zoom-label`, `body.className`, and `#help[hidden]` to confirm each one acted.
- Click a pin, press `Tab`, `Esc`, and click empty canvas; check the pin gets `.on` and its text unfolds inside the frame (nothing clipped). Every pin must have a `data-note`. Drag across a note list and confirm `getSelection()` holds its text and the board did not pan.
- Mobile: screenshot at a phone viewport (e.g. `agent-browser set device "iPhone 14"`). The title pill and toolbar must stay on one line inside the screen, and `#help` must fit. Dispatch two touch `PointerEvent`s on `#canvas` and confirm `#zoom-label` changes.
- Wait for every file write to finish before the screenshot that checks it.

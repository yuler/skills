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
   When created under `prototypes/`, `init.sh` keeps the canvas shell (`board.css`, `board.js`) in a single repo-shared directory at `prototypes/_board/` (automatically syncing it to the latest template on each run; run `scripts/init.sh --sync <repo>/prototypes` to update `_board/` without creating a board) and writes only a thin `index.html`, `screens.js`, and `screens.css` into `prototypes/<name>/`. `board.js` injects the toolbar, help panel, navigator, toast, and canvas DOM automatically. `init.sh` refuses an existing board directory; to change an existing board, edit it in place. (For a standalone directory outside `prototypes/`, `init.sh` copies `board.css` and `board.js` alongside `index.html`.)
   If `<repo>/mise.toml` exists, `init.sh` also copies `template/prototypes.sh` to `<repo>/scripts/prototypes.sh` when missing (never overwriting an existing one). When `[tasks.prototypes]` is not yet in `mise.toml`, add it (`run = "./scripts/prototypes.sh"`) along with `gum = "0.17.0"` under `[tools]` if `gum` is not already declared. `prototypes.sh` ignores `_`-prefixed directories (`_board/`, `_shared/`).
4. **Draw** the screens (see [Drawing](#drawing)). Leave `prototypes/_board/` (`board.js` and `board.css`) untouched as shipped.
   - **Shared project assets (optional):** when iterating across multiple boards in the same repo, put reusable project design tokens, shared component CSS, or helper JS in `prototypes/_shared/` (created on demand, not by `init.sh`) and load them with `<link rel="stylesheet" href="../_shared/...">` / `<script src="../_shared/...">` before the board's own `screens.css` / `screens.js`. Keep per-board overrides in the board directory so editing one board does not silently break earlier rounds.
   - **≤ 3 simple screens:** draw directly in `screens.js` and `screens.css`.
   - **> 3 screens or any multi-state screen:** split into one file per screen under `screens/<id>.js` (plus optional `screens/helpers.js` for shared chrome/components) and keep `screens.js` as a thin manifest of `ROWS` and `VARIANTS`. Load them with plain `<script src="./screens/...">` tags before `screens.js` in `index.html` (not `<script type="module">`, which fails over `file://`). Each screen file registers onto `window.SCREENS[id] = (variantId) => html`.
   - **Multi-state screens:** keep all states of one screen in a single file (`screens/login.js`), registering `window.SCREENS['login-idle']`, `window.SCREENS['login-waiting']`, etc. Put the page in one `ROWS[]` entry with `states: [{ id, label, notes? }]`: all states of that page sit side-by-side inside the same row & column (`01a | 01b | 01c` on single-column boards, or `[A01a | A01b]` under Column `A`, `[B01a | B01b]` under Column `B` on multi-device/multi-variant matrices). Optionally set `ROWS[].group` to render a full-width section divider.
5. **Verify in a browser** (see [Verify](#verify)). Done when every frame has been seen in both modes with nothing clipped or overlapping, and every toolbar control has been clicked.
6. **Hand over** the `file://` URL and a short summary per column, then ask which columns, or which parts of which columns, to keep. Each later round: redraw, re-check against the inventory, verify again.

The board stays in the repo as the design reference the clients are built from; commit it like any other file.

## The fixed form

`board.js` reads two globals from `screens.js`:

```js
window.ROWS = [{ id, no, title, group, notes: [], states: [{ id, label, notes: [] }] }]
window.VARIANTS = [{ name, concept, traits: [], cls, frame, meta, screens: { [id]: () => html } }]
```

- `name`, `concept` (one sentence), `traits` (3–5 bullets) fill the column head; `no`, `title`, `notes` fill the row label.
- `cls` is optional and is added to the column head and every cell of that column, so `screens.css` can give a whole column its own variables (a platform's greys, fonts, radii).
- `frame` is optional and wraps every screen in that column with a built-in device preset (`phone`, `tablet`, `tablet-landscape`, `watch`, `desktop`, `browser`), also supplying a default `meta`. For per-screen options (e.g. `url`, `title`, `cls`, `chrome: false`), call `BOARD.frame(preset, html, opts)` inside the screen renderer (auto-wrapping skips cells that already return a `BOARD.frame`). Omit `frame` for bespoke chrome (e.g. foldable creases, tiling WMs, overlays).
- `meta` is optional (e.g. `'iPhone 6.9" · 440×956 pt'`) and is shown beside the cell ID above each frame (falls back to the preset's default meta or short column name).
- `group` is optional on `ROWS[]` and renders a full-width section divider whenever the group name changes.
- Cell IDs follow `[Column A-Z][Row 01-99][State a-z]`, omitting unused layers: `01` (single col & state), `01a` (single col, multi-state), `A01` (multi-col, single state), `A01a` (multi-col, multi-state).
- When split into `screens/*.js`, each file registers `window.SCREENS[row.id] = (variantId) => html`, and `screens.js` wires each variant's `screens` map from `window.ROWS` and `window.SCREENS` (`board.js` stays unchanged).

The toolbar is `[−] zoom [+] | Fit | 100% | Notes | light/dark | help` (all icons except the zoom label; a page label appears after a page jump), in English. Controls: drag to pan, Space + drag pans anywhere, wheel scrolls, ⌘/Ctrl + wheel or pinch zooms, click a screen to select it in place (highlights frame and scopes `Tab`/`[`/`]` pins without zooming or panning), double-click a screen to center it at 100%, click empty canvas or `Esc` to clear selection, `↑↓←→` or `1`–`9` (multi-digit e.g. `10` with a short pause when needed) jump to a page without changing zoom (highlights the page frame and shows `A01 · 01/11` in the toolbar), `+` `-` zoom, `F` fit, `0` 100%, `N` inline notes, `T` light/dark, `?` help, click a pin to unfold its note (click again or click in inline mode to copy with a toast), `Tab`/`Shift+Tab` or `[`/`]` to cycle pins within the current page to show its note, `Esc` closes the note or help. On touch screens: one finger pans, two fingers pinch-zoom (and pan), tap a pin for its note; on touch/mobile, `−`/`+` are hidden in favor of pinch-zoom and a Nav compass button toggles a floating page & pin navigator above the toolbar; the help panel shows the touch controls instead of mouse/keys. Light is the default and the mode lives in `?mode=`. Keep this set exactly; the user knows it from every other board.

**Selectable text** is limited to column heads, row labels, per-cell headers (`.cell-head`, auto-rendered above each frame with `.cell-id` like `A01` / `01a` plus `.cell-meta` device/state info; drag to select or click `.cell-id` to copy), and elements with class `code` or `note`. Everything else is a picture: dragging on it pans. Put `class="code"` on commands, config snippets, or anything else the reader will want to copy, and `class="note"` on annotation lists and captions under a frame.

## Drawing

- **Placeholders, not mockups.** Blocks name the slot ("Instruction · multiline"), grey bars stand in for body text, and real words appear only where they carry the design (labels, shortcuts, commands). Mark changed words in bars with the accent when a diff matters.
- **Annotations (three distinct layers):**
  - **`ROWS[].notes` (row label):** screen-level, cross-variant design rationale — what the screen or state is for, shared invariants, or key differences across columns.
  - **In-frame `[data-note]` pins (`.pin` / `.pin-r`):** element-level decisions anchored directly on or beside the exact UI element they explain (inside a `position: relative` target element or inline next to the control), with the explanation in `data-note="…"` (plain text, quotes escaped). Anchor pins near the right edge of a frame with `.pin-r` (`right:` + `flex-direction: row-reverse`) so the unfolded text grows inward. Never collect pins into a bottom or corner strip detached from the UI elements they describe. `board.js` makes every `[data-note]` focusable; click or `Tab` adds `.on` and `board.css` unfolds `::after`; the `Notes` toggle (`body.inline-notes`, `?notes=inline`) keeps every pin unfolded. `template/screens.css` ships starter `.pin` / `.pin-r` styles.
  - **Below-frame `.note` list:** copyable numbered summary underneath a frame (`class="note"`) for at-a-glance scanning or text selection when a cell carries multiple annotations.
- **Frames:** use built-in presets via `VARIANTS[].frame` (`phone`, `tablet`, `tablet-landscape`, `watch`, `desktop`, `browser`) or `BOARD.frame(preset, html, opts)` for standard devices; override `.bf-*` sizes in `screens.css` when comparing devices at custom scale. `watch` automatically reserves the watchOS top-right system clock bar (`9:41`, opt out via `chrome: false`) so watch screens stay clear of the status-bar safe area. Draw custom frames in CSS only for bespoke chrome (foldable creases, tiling-WM desktops, or popovers sitting over another app).
- **Platform columns follow the platform.** Use its native structure (menu bar popover, tray flyout, tiled window), its shortcut modifier (⌘ vs Ctrl), and its fonts and greys via the column's `cls`. Keep one product accent unless the user asks otherwise.
- **Colours & light/dark mode:** `board.css` defines neutral greys plus Apple system blue for light and dark (`--bg`, `--fg`, `--dim`, `--line`, `--fill`, `--pri`, `--acc`, …). Build on these variables (and `body.light` overrides in `screens.css`) so both modes work automatically when toggling `T` / `?mode=light|dark`. **Never duplicate a screen into separate `light` / `dark` states or variants** — light/dark is a board-level mode, not a multi-state cell split. Only lock a frame to a fixed background when the target hardware/product itself is strictly single-mode (e.g. a pure-black OLED watch).
- **Row label alignment:** `.row-label` aligns to the top of each row (`align-self: start`) alongside the device frames, so tall frames (e.g. phone or tablet next to a watch) never push the left-hand description down into vertical center.
- **Language:** board content follows the user's language; the toolbar and help panel stay English.

## Verify

Use `agent-browser` when available, otherwise `chromium --headless --screenshot`.

- Screenshot at a viewport large enough to read the frames (e.g. 3800×4300) with `?mode=light` and `?mode=dark`, then crop and look at every frame. Fix clipped text, overlapping annotations, and blocks that run outside their frame.
- Click `−`, `+`, `Fit`, `100%`, light/dark, and help; press `F`, `0`, `T`, `?`, `Esc`; read `#zoom-label`, `body.className`, and `#help[hidden]` to confirm each one acted.
- Click a pin, press `Tab`, `Esc`, and click empty canvas; check the pin gets `.on` and its text unfolds inside the frame (nothing clipped). Every pin must have a `data-note`, sit directly on or beside the UI element it describes (not bunched in a strip), and avoid covering key labels. Drag across a note list and confirm `getSelection()` holds its text and the board did not pan.
- Mobile: screenshot at a phone viewport (e.g. `agent-browser set device "iPhone 14"`). The title pill and toolbar must stay on one line inside the screen, and `#help` must fit. Dispatch two touch `PointerEvent`s on `#canvas` and confirm `#zoom-label` changes.
- Wait for every file write to finish before the screenshot that checks it.

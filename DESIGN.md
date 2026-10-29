---
name: Glycosport
description: The website as plain answers to a careful athlete's questions; the watch reading glucose over real terrain is the one picture that proves it.
colors:
  clay: "oklch(64.8% 0.103 47)"
  clay-text: "oklch(52.2% 0.104 44)"
  pine-ink: "oklch(29.2% 0.032 165)"
  pine-ink-2: "oklch(38.3% 0.04 166)"
  pine-muted: "oklch(45.4% 0.026 159)"
  paper: "oklch(97.5% 0.004 122)"
  sheet: "oklch(99% 0.003 128)"
  band: "oklch(95.1% 0.009 129)"
  rule: "oklch(85.8% 0.015 142)"
  contour: "#7A5634"
  contour-index: "#6A4426"
  graticule-ink: "#1F4F78"
  terrain-fill: "#E2D8C8"
  glucose: "#2B8AC0"
  carbs: "#C2410C"
  insulin: "#6D28D9"
  range-in: "#FFFFFF"
  range-high: "#FF5500"
  range-critical: "#FF0055"
  switch-on: "#2F8F4E"
  watch-face: "#0E1311"
typography:
  display:
    fontFamily: "IBM Plex Sans Condensed, Arial Narrow, sans-serif"
    fontSize: "clamp(2.5rem, 1.6vw + 1.4rem, 3.5rem)"
    fontWeight: 700
    lineHeight: 1.02
    letterSpacing: "-0.01em"
  section:
    fontFamily: "IBM Plex Sans Condensed, Arial Narrow, sans-serif"
    fontSize: "clamp(2rem, 2.5vw + 1rem, 3.5rem)"
    fontWeight: 700
    lineHeight: 1.05
    letterSpacing: "-0.01em"
  title:
    fontFamily: "IBM Plex Sans Condensed, Arial Narrow, sans-serif"
    fontSize: "clamp(1.25rem, 0.75vw + 0.875rem, 1.625rem)"
    fontWeight: 700
    lineHeight: 1.2
  body:
    fontFamily: "IBM Plex Sans, system-ui, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 400
    lineHeight: 1.6
  lead:
    fontFamily: "IBM Plex Sans, system-ui, sans-serif"
    fontSize: "clamp(1.125rem, 0.35vw + 1rem, 1.375rem)"
    fontWeight: 400
    lineHeight: 1.45
  label:
    fontFamily: "IBM Plex Sans, system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.4
  numeral:
    fontFamily: "IBM Plex Mono, ui-monospace, monospace"
    fontSize: "0.75rem"
    fontWeight: 500
    lineHeight: 1
    fontFeature: "tnum"
rounded:
  none: "0px"
  full: "50%"
spacing:
  3xs: "2px"
  2xs: "4px"
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "24px"
  xl: "40px"
  2xl: "64px"
  3xl: "96px"
  4xl: "144px"
  container: "1440px"
  gutter: "64px (24px under 60rem, 16px under 40rem)"
components:
  store-row:
    textColor: "{colors.pine-ink}"
    typography: "{typography.body}"
    height: "56px"
  store-row-linked:
    backgroundColor: "{colors.pine-ink}"
    textColor: "{colors.paper}"
  segmented-button:
    backgroundColor: "transparent"
    textColor: "{colors.pine-ink}"
    rounded: "{rounded.none}"
    height: "44px"
  segmented-button-active:
    backgroundColor: "{colors.pine-ink}"
    textColor: "{colors.paper}"
  quiet-button:
    backgroundColor: "transparent"
    textColor: "{colors.pine-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.none}"
  step-marker:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.pine-ink}"
    typography: "{typography.numeral}"
    rounded: "{rounded.full}"
    size: "34px"
  policy-dialog:
    backgroundColor: "{colors.sheet}"
    textColor: "{colors.pine-ink}"
    rounded: "{rounded.none}"
    width: "calc(100% - 32px), at most 44rem"
---

# Design System: Glycosport

Scope: the web pages in `web/`: one page per language (`ca.html`, `es.html`, `en.html`), the landing first and the guide at the end, and their policy dialogs. All built by `store/tools/make-guide.py`. The iPhone and Android apps keep their own system and are not documented here. Locked by a Hallmark redesign (full depth, theme: the kept brand); `web/css/tokens.css` is the source of truth for the scale and the brand colours; `web/base.css` holds the base rules and `web/site.css` the page styles, all three shared by the three languages and written by the generator (`site.css`) or the Hallmark scaffold.

## Overview

**North star: "Plain answers, real terrain."** The landing page reads like an honest interview: each section is a question a careful athlete with type 1 diabetes would ask (how does the reading get there, what does it do, what do I see on the phone, does it work with mine, is it safe, where do I get it), answered briefly. The guide follows at the end of the same page: setup in six steps, the watch apps in detail, and what to do when something is off; the index strip jumps to it.

The one picture that carries the page is the hero: the real relief of Pumori and the Khumbu (AWS Terrain Tiles, SRTM) full-bleed behind the copy, the clay trail drawing itself, and the watch reading glucose over it. Right under the hero, the example outing plots glucose over the elevation; scrubbing it moves the watch and the pin on the trail. On phones the map sits directly above that chart, never with text between them.

Paper is a faintly green near-white with a slightly lighter sheet for panels and a deeper band for one section; ink is pine, never black. Structure comes from hairline rules and generous section gaps, not cards. The only dark surfaces are the watch, the phone and the watch's own chips.

## Colors

- **Clay** (`clay`): the brand and the route: the trail, the step connectors, store icons, the disclosure plus signs, link underlines on hover. A line and a symbol, never a fill behind text. **Clay text** (`clay-text`): links and focus rings, 4.5:1 on paper.
- **Pine** (`pine-ink`): headings, body, rules that frame. `pine-ink-2` for the hover of a filled store row. `pine-muted` for secondary prose and captions.
- **Paper** (`paper`) is the ground; **sheet** (`sheet`) the hero panel, the plot, the disclaimer and the dialogs; **band** (`band`) the one section that changes paper (does it work with mine).
- **Map field**: contours in brown at two weights, the graticule in blue, terrain fill under the glucose curve.
- **Data and state** are fixed by the apps and the watch: glucose blue, carbs vermilion, insulin violet, and the watch's own range colours (white in range, orange above, raspberry below or past 250). No page reassigns them.

## Typography

Three families, all IBM Plex: **Plex Sans Condensed 700** for every heading in sentence case (the display, the questions, item titles), **Plex Sans** for prose, labels and controls, **Plex Mono** only for numbers (the clock, ticks, thresholds, step numbers, the watch's age chips). Labels are the body face a step smaller, sentence case and untracked; nothing on the page is set in tracked capitals. The hero headline is the owner's slogan, three short lines; the questions are set at the section size (about 52px at 1440).

## Layout

Mobile first. Container 1440px with a 64px gutter (24 under 60rem, 16 under 40rem), centred; at 1920 only the gutters grow. Desktop grids are 12 columns: a question on columns 1 to 5, its answer on 6 to 12; wide compositions (the data paths, the feature rows, the compatibility pair) span all twelve. The hero is one screen at 1440 x 900: the copy panel on columns 7 to 12 over the relief, the watch at the container's left edge on the terrain. Sections are separated by hairline rules and 120 to 144px; the band section changes paper instead of drawing a rule.

## Elevation & Depth

Flat paper. A shadow means a raised object: the hero copy panel over the map, the watch, the phone, the last screen and the open dialog. Hairlines separate everything else.

## Shapes

Square frames and buttons (0 radius). Round geometry means a point on a route or a real device: the watch, step markers, data-path stations, the plot's reading dot; the phone and its screenshot keep their real radii.

## Components

- **Nav:** the logo home at the left; one text link to the guide and the three languages at the right. The current language is underlined in clay.
- **Index strip:** a ruled row of equal links in Plex Sans Condensed, sentence case (compatible watches, the guide, troubleshooting). It sits under the example outing (never between the map and the outing), pins to the top once scrolled past, and marks the section being read in pine. Short labels under 641px.
- **The path:** from 1024px, a 2px dashed clay trail (9px dash, 7px gap) runs down the left gutter of every section, and each heading is a waypoint: a 15px hollow pine ring on the trail. It ends at the last section, troubleshooting.
- **Store rows:** a clay icon, the store over its platform, and "aviat" until the store page exists; a linked row becomes a pine filled row. They appear twice on the landing page: in the hero and in the close beside one last screen.
- **Questions:** an `h2` ending in a question mark, the answer under or beside it. No eyebrows, no icon tiles.
- **The example outing:** plot with glucose, range band, carb entries and the grey no-data stretch, a replay control and the legend; the watch and the trail pin follow the same minute.
- **The phone:** one device frame with real screenshots, iPhone or Android, tabs and the open session as in the app.
- **Guide:** numbered stations (the page's path is their only line), a boxed iPhone warning, disclosures for the Glance, the Data Field, Sessions and export, the troubleshooting table, the freshness scale.
- **Policy dialog:** sheet, pine border, a square close button; the links still open the standalone pages without JavaScript.

## Do's and Don'ts

### Do:
- **Do** answer one question per screen in the landing part; long instructions belong in the guide at the end.
- **Do** keep the map directly above the example outing on phones.
- **Do** set every number in Plex Mono with tabular figures, and every heading in Plex Sans Condensed in sentence case.
- **Do** take every colour, face and spacing from the tokens (`web/css/tokens.css` and the page `:root`).
- **Do** use the product's own data colours and the watch's own words where the guide quotes the device.

### Don't:
- **Don't** set labels in tracked capitals or put a small label above a heading.
- **Don't** use clay as a fill behind text, or black for ink.
- **Don't** put cards inside cards or separate paper blocks with shadows.
- **Don't** invent numbers, testimonials or store links; a store row says "aviat" until the page exists.

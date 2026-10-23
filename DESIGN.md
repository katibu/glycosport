---
name: Glycosport
description: The web guide as one excursion-map sheet; glucose drawn as one more route over real terrain.
colors:
  clay: "#C27A56"
  clay-text: "#9A5434"
  clay-soft: "#F1DFD3"
  pine-ink: "#1C3128"
  pine-muted: "#4A5B51"
  paper: "#FAFAFA"
  sheet: "#FFFFFF"
  hairline: "#C3CDC2"
  contour: "#7A5634"
  contour-index: "#6A4426"
  graticule-ink: "#1F4F78"
  terrain-fill: "#E2D8C8"
  glucose: "#2B8AC0"
  carbs: "#C2410C"
  insulin: "#6D28D9"
  range-high: "#FF5500"
  range-critical: "#FF0055"
  switch-on: "#2F8F4E"
  watch-face: "#0E1311"
typography:
  display:
    fontFamily: "Alumni Sans, IBM Plex Sans Condensed, Arial Narrow, sans-serif"
    fontSize: "clamp(2.75rem, 4.2vw, 4.25rem)"
    fontWeight: 700
    lineHeight: 0.95
    letterSpacing: "0"
  headline:
    fontFamily: "Alumni Sans, IBM Plex Sans Condensed, Arial Narrow, sans-serif"
    fontSize: "clamp(1.75rem, 2.8vw, 2.375rem)"
    fontWeight: 700
    lineHeight: 1.05
    letterSpacing: "0.1em"
  title:
    fontFamily: "Alumni Sans, IBM Plex Sans Condensed, Arial Narrow, sans-serif"
    fontSize: "1.625rem"
    fontWeight: 700
    lineHeight: 1.1
  body:
    fontFamily: "IBM Plex Sans, -apple-system, Segoe UI, Roboto, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 400
    lineHeight: 1.6
  lead:
    fontFamily: "IBM Plex Sans, -apple-system, Segoe UI, Roboto, sans-serif"
    fontSize: "1.1875rem"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "IBM Plex Sans Condensed, IBM Plex Sans, Arial Narrow, sans-serif"
    fontSize: "0.8125rem"
    fontWeight: 600
    lineHeight: 1.2
    letterSpacing: "0.12em"
  numeral:
    fontFamily: "IBM Plex Mono, ui-monospace, SF Mono, Menlo, monospace"
    fontSize: "0.75rem"
    fontWeight: 500
    lineHeight: 1
    letterSpacing: "0.04em"
    fontFeature: "tnum"
rounded:
  none: "0px"
  full: "50%"
spacing:
  hairline-gap: "5px"
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "24px"
  box: "28px"
  column-gap: "48px"
  section: "64px"
  section-mobile: "44px"
components:
  segmented-button:
    backgroundColor: "transparent"
    textColor: "{colors.pine-ink}"
    typography: "{typography.body}"
    rounded: "{rounded.none}"
    padding: "0 18px"
    height: "44px"
  segmented-button-active:
    backgroundColor: "{colors.pine-ink}"
    textColor: "{colors.paper}"
  utility-button:
    backgroundColor: "transparent"
    textColor: "{colors.pine-ink}"
    typography: "{typography.numeral}"
    rounded: "{rounded.none}"
    padding: "8px 12px"
  utility-button-hover:
    backgroundColor: "{colors.sheet}"
  legend-box:
    backgroundColor: "{colors.sheet}"
    textColor: "{colors.pine-ink}"
    rounded: "{rounded.none}"
    padding: "22px 28px"
  store-row:
    textColor: "{colors.pine-ink}"
    typography: "{typography.body}"
    height: "52px"
    padding: "6px 0"
  jump-strip-link:
    textColor: "{colors.pine-ink}"
    typography: "{typography.headline}"
    padding: "14px 12px"
  jump-strip-link-current:
    backgroundColor: "{colors.pine-ink}"
    textColor: "{colors.paper}"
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
    width: "min(44rem, calc(100vw - 32px))"
---

# Design System: Glycosport

Scope: the web surfaces only (the pages in `web/`, `ca.html`, `es.html`, `en.html`, and their policy dialogs). The iPhone and Android apps keep their own dark app language (IBM Plex, own tab bar) and are not documented here.

## Overview

**Creative North Star: "The Excursion Sheet"**

The page is one printed excursion map, of the kind ICGC or Editorial Alpina publish: a neatline frames the first viewport, the map field is real terrain, the product is explained in the legend, and glucose is drawn as one more route. The terrain is the real Pumori (7161 m) and the Khumbu, Nepal, rendered from AWS Terrain Tiles (SRTM, NASA) as shaded relief with elevation tints (moraine browns to snow, light from the north-west), contours every 100 m with an index line every 500 m, a graticule at real coordinates, north arrow, kilometre scale bar and sheet number. The real trail from Gorak Shep to Kala Patthar is drawn in clay.

The ground is a near-white paper (#FAFAFA) with pure white legend and inset boxes; ink is a deep pine, never black. Structure comes from ruled frames and hairlines, the way a map legend is built, not from cards, fills or shadows. Below the sheet the guide reads as a route: on desktop a dashed clay trail runs down the left margin and every section heading is a waypoint on it; setup steps are numbered stations joined by the same dashed clay line. The only dark surfaces are the watch and the phone, shown as the real devices.

Density is calm and legible: one prose column at 36-40rem, generous section rhythm (64px), and every number set in mono so it reads as a measurement. The map is a field, not a poster: it carries no place names (the owner removed them) and its single authored motion is the trail drawing itself on load.

**Key Characteristics:**
- Near-white paper with white ruled boxes; pine ink; clay as the one brand accent and the route colour.
- Real terrain as the hero field, with true cartographic furniture and no place names.
- Square ruled frames everywhere; round shapes only for waypoints, stations and real devices.
- Alumni Sans for headings and the index strip, IBM Plex Sans for prose, Plex Sans Condensed for map and legend labels, Plex Mono for every number.
- One authored motion: the clay trail draws itself; everything else stays still.

## Colors

A pale, cool paper with pine ink, warm earth contours and one clay accent; data colours are fixed by the product, not by the page.

### Primary
- **Expedition Clay** (`clay`): the brand. The trail on the map, the dashed margin trail and step connectors, store-row arrows, legend symbols, focus rings, the plus/minus of disclosures. Used as line and symbol, almost never as a fill behind text.
- **Fired Clay Text** (`clay-text`): clay deepened to 4.5:1 on paper for links and small clay text (watch-family headings).
- **Clay Wash** (`clay-soft`): text selection only.

### Neutral
- **Pine Ink** (`pine-ink`): all headings, body text, the neatline, frames, pressed segments and the current jump link (inverted to paper text).
- **Pine Muted** (`pine-muted`): secondary prose, captions, definitions, footer.
- **Map Paper** (`paper`): page ground, the inner gap of the double neatline, and the fill of hollow waypoints.
- **Legend White** (`sheet`): legend panel, inset boxes (compatible watches, warning, disclaimer), the plot, policy dialogs, hover fill on ruled buttons.
- **Hairline** (`hairline`): row dividers inside a ruled frame; the frame itself is always pine.

### Map Field
- **Contour Brown** (`contour`, at .45 opacity, 0.8 stroke) and **Index Contour** (`contour-index`, at .8 opacity, 1.5 stroke): the 100 m and 500 m contours over the relief.
- **Graticule Blue** (`graticule-ink`; lines in rgba(43,108,160,.55)): coordinate lines and their mono labels.
- **Terrain Fill** (`terrain-fill`): the elevation silhouette under the glucose curve in the example ride.

### Data and State (shared with the watch and the apps)
- **Glucose Blue** (`glucose`): the glucose curve. **Carbs Vermilion** (`carbs`): carb entries. **Insulin Violet** (`insulin`): insulin entries.
- Range on the watch face: white in range, **Range Orange** (`range-high`) above range up to 250, **Range Raspberry** (`range-critical`) below range or above 250.
- **Switch Green** (`switch-on`): the read-only trust mark and switches that are on; the target band in the plot is the same green at 10%.
- **Watch Face** (`watch-face`): the watch inset and data chips, as on the device.

### Named Rules
**The Shared Meaning Rule.** Glucose is blue, carbs vermilion, insulin violet, and the range colours are the watch's own. No web surface reassigns them to decoration.

**The Clay Is the Route Rule.** Clay marks the path: the trail, the margin route, step connectors, arrows and symbols. It is not a section background or a button fill.

**The Pine, Not Black Rule.** Ink is pine (`pine-ink`); pure black appears only inside device mockups.

## Typography

**Display Font:** Alumni Sans (with IBM Plex Sans Condensed, Arial Narrow)
**Body Font:** IBM Plex Sans (with system sans)
**Label/Mono Font:** IBM Plex Sans Condensed for map and legend labels; IBM Plex Mono for every number and coordinate

**Character:** Alumni Sans is the tall, narrow lettering of a map's place names and sheet titles; Plex keeps the prose and the numbers in the brand family the apps already use.

### Hierarchy
- **Display** (Alumni Sans 700, clamp(2.75rem, 4.2vw, 4.25rem), 0.95): the sheet title in the legend, once per page.
- **Headline** (Alumni Sans 700, clamp(1.75rem, 2.8vw, 2.375rem), 1.05, +0.1em, uppercase): section headings, set like place names in the margin column.
- **Title** (Alumni Sans 700, 1.625rem, 1.1): legend terms, boxed-note titles, disclosure titles. The closing line is Alumni Sans 600 at 2rem.
- **Body** (Plex Sans 400, 1.0625rem, 1.6): prose, held to 36-40rem. **Lead** (1.1875rem, 1.5, muted) opens a section.
- **Label** (Plex Sans Condensed 600, 0.8125rem, +0.12em, uppercase): captions that name a block they sit directly on (store list, picker, freshness scale, watch families); map-field labels and the data-path station names in Condensed 600.
- **Numeral** (Plex Mono 500, 0.75-1.375rem, tabular): graticule and sheet-edge text, plot ticks, the ride clock, step numbers, language codes, chips, dates.

### Named Rules
**The Every Number in Mono Rule.** Coordinates, minutes, mg/dL, thresholds, step counters and language codes are set in Plex Mono with tabular figures.

**The Alumni Owns Headings Rule.** Alumni Sans is for h1-h3, the jump strip and the closing line; it never sets prose or numbers.

## Layout

The CSS is mobile first: the base is the phone at 375px and `min-width` queries at 561, 641, 761, 861 and 1024px add columns. On a phone the sheet stacks legend, map field and profile, so the headline, intro and store rows fill the first viewport; the watch inset (148px) sits in the lower right corner of the map, as on desktop, so map pin, watch and profile read together on one screen; from 1024px it is the two-column map sheet (field 1.5fr, legend 1fr) with the example ride as a full-width profile strip below. In the legend the store rows come right after the intro. A store row with a link is a filled pine button, 60px tall, with a clay arrow; without a link it is a ruled row tagged «aviat». The jump menu sits under the sheet as the index strip, a ruled row of equal cells, and becomes a fixed strip at the top once scrolled past.

Content sections use a two-column grid on desktop: a 15rem margin column with the sticky section heading, 48px gap, content on the right; each section is separated by a pine rule and has 64px vertical padding (44px under 760px). Under 1024px headings move above content. Container max width is 78rem with 16px inline padding on phones and 20px from 561px. Inner boxes pad 22-28px; rows in ruled tables pad 12-18px.

### Named Rules
**The Waypoint Rule.** From 1024px up, a 3px dashed clay trail (9px dash, 7px gap) runs down the left margin of every section, and each section heading is a waypoint: a 15px hollow pine ring on paper.

## Elevation & Depth

Flat. Depth on paper is drawn, not cast: the sheet and policy dialogs get a double neatline (a 1px pine rule, a 5px paper gap, a second 1px pine rule), built from spread-only rings. Real shadow is reserved for objects that are physically raised: the watch inset, the phone mockup, the open policy dialog, and the fixed jump strip (a faint 2-10px pine shadow).

### Shadow Vocabulary
- **Neatline** (`box-shadow: 0 0 0 5px var(--paper), 0 0 0 6px var(--ink)`): the sheet frame and dialogs; the footer echoes it above its rule.
- **Device lift** (`box-shadow: 0 30px 60px -20px rgba(28,49,40,.35), 0 0 0 1px rgba(28,49,40,.14)`): the phone mockup only.
- **Strip lift** (`box-shadow: 0 2px 10px rgba(28,49,40,.08)`): the fixed jump strip.

### Named Rules
**The Drawn Depth Rule.** Paper elements are separated by rules, never by shadows; a shadow means a real object sits on the sheet.

## Shapes

Frames are square (0 radius) and ruled in 1px pine: the sheet, legend boxes, plot, segmented pickers, utility buttons, dialogs and symbol tiles. Rows inside a frame divide with hairlines. Round geometry has one meaning, a point on a route: section waypoints, data-path stations, step markers, the plot's reading dot and the round watch inset. The app station on the data path is a clay square. Device mockups keep their real radii.

## Components

### Buttons
Ruled and quiet: buttons look like boxes printed on the sheet.
- **Shape:** square, 1px pine border.
- **Segmented pickers** (platform, app device, language): adjacent cells share borders; 44px tall; pressed cell is pine with paper text.
- **Utility buttons** (replay, copy): Plex Mono uppercase, transparent; hover fills legend white. Hit areas extend with an invisible overlay.
- **Focus:** 2px clay outline, 3px offset, everywhere.

### Store Rows
Legend entries rather than buttons: a 36px ruled symbol tile with a clay icon, the store name over a muted platform line, and a clay arrow that slides 4px on hover (cubic-bezier(.16,1,.3,1), .2s). Rows divide with hairlines under a pine top rule.

### Legend Boxes
White inset boxes with a 1px pine frame and 22-28px padding: compatible watches, the iOS warning, the read-only disclaimer. Feature entries are a legend list: 44px ruled symbol tile, Alumni term, muted description.

### Navigation
The index strip: Alumni Sans 700 uppercase, +0.1em, equal cells between pine rules with pine dividers; hover legend white; current section inverted. Under 640px labels switch to short forms.

### Route Lists
Setup steps are 34px hollow pine rings with Plex Mono numerals, joined by a 2px dashed clay line. The data path is a horizontal chain of stations (13px hollow rings, 3px pine line; dashed where the link is slow; the app as a clay square; the watch filled pine), turning vertical under 760px.

### Map Field
Shaded relief raster with contours, graticule, north arrow, scale bar and two sheet-edge tabs in Plex Mono (place line top left, sheet number and contour interval bottom right). No place names. The clay trail draws itself over 2.4s on load and is static under reduced motion.

### Policy Dialog
Legend white with the double neatline and a 55% watch-face backdrop; square 44px close button; mono "updated" line; content in ruled definition rows. Links still reach the standalone pages without JavaScript.

## Do's and Don'ts

### Do:
- **Do** frame every paper block with a 1px pine rule and divide its rows with hairlines.
- **Do** set every number, coordinate and code in IBM Plex Mono with tabular figures.
- **Do** keep clay for routes, symbols, arrows and focus; use the deepened clay for clay-coloured text.
- **Do** use the real watch range colours and the glucose blue, carbs vermilion and insulin violet whenever data appears.
- **Do** keep the logo, clay and IBM Plex; Alumni Sans only for headings, the index strip and the closing line.
- **Do** keep motion to the trail drawing itself, and respect reduced motion.

### Don't:
- **Don't** put place names on the map field.
- **Don't** tint the ground green-grey or cream; the paper is #FAFAFA with white boxes.
- **Don't** separate paper blocks with shadows or rounded cards; rounding is for route points and real devices.
- **Don't** use black for ink or dark sections outside the watch and phone.
- **Don't** reuse the uppercase label style as a kicker above a heading; it only names the block it sits on.

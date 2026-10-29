---
version: 2
slug: "docs-guia-html"
primary_target: "web/ca.html"
related_targets: ["store/tools/make-guide.py", "web/css/tokens.css"]
---

# Web (web/ca.html, es.html, en.html)

Scope: one page per language: the landing (Mode Persuade), then the guide at the end (Mode Read).
Visitor: an athlete with a MiniMed pump, a FreeStyle Libre or a Dexcom, and a Garmin who discovers Glycosport; must grasp it in seconds and get the apps; the guide serves them once they use it.
Proof in the first viewport: the watch reading glucose over the real relief, driven by the example outing right under the hero.
Constraints: keep the logo, clay accent #C27A56 and IBM Plex; the relief map stays as the hero's background (owner's request); on phones the map sits directly above the example outing. Avoid: cold medical look, sport-ad look (neon, black, epic slogans), tracked-caps labels, losing the guide's clarity.

## Direction contract

THESIS: Plain answers, real terrain. The landing page is a conversational FAQ: each section a question a careful athlete would ask, answered briefly; the guide follows at the end of the page.

SYSTEM: DESIGN.md (locked by a Hallmark redesign, full depth, theme: the kept brand; `web/css/tokens.css` is the source of truth).

STORY: the visitor sees the watch read glucose over the terrain and the outing play beneath it, reads the honest answers (how the reading gets there and how late, what it does, what the phone shows, what it needs, why it is safe), and gets the apps from the store rows in the hero or the close; then follows the guide.

FIRST VIEWPORT: the relief full-bleed; the copy panel (slogan, one sentence, the three store rows) on columns 7 to 12; the watch on the terrain at the container's left edge. On phones: the copy, then the map with the watch, then the outing.

Signature interaction: the example outing plays once; scrubbing it moves the watch and the pin on the trail.

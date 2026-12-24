# FII Declarative Animation & Transition Guide

Animations are designed for **1:1 parity between Slidev browser preview and native PowerPoint OOXML**, without GSAP or heavy JS motion libraries.

## 1. Slide Transitions (Frontmatter)

Set a deck default in `deck.yaml` / Slide 1 headmatter, or override per slide:

```yaml
---
transition: fade   # fade | push | morph | none
---
```

| Value | Slidev Preview | PowerPoint OOXML (`<p:transition>`) | When to Use |
|---|---|---|---|
| `fade` | Smooth cross-fade | `<p:fade/>` | Default for executive / formal decks |
| `push` | Left slide transition | `<p:push dir="l"/>` | Step-by-step progression / timeline |
| `morph` | Smooth slide transition | `p159:morph` (with `<p:fade/>` fallback) | Architecture evolution, zooming into one module |
| `none` | Instant cut | None | Fast static handout decks |

### Using Morph Across Consecutive Slides
Add the same `morph="unique-key"` prop to matching components on two consecutive slides (with `transition: morph` on the destination slide). `build.py` automatically prefixes shape names with `!!unique-key-1`, `!!unique-key-2`, which triggers native PowerPoint Morph object matching.

## 2. Step-Grouped Entrance Animations (`step` & `anim`)

Attach `step="1"`, `step="2"`, ... to high-level semantic blocks (cards, columns, rows, architecture layers, flow groups — **never** to individual text spans!).

```html
<FiiGroup title="执行不连续" color="blue" step="1" anim="fly-up">...</FiiGroup>
<FiiGroup title="不能自主协作" color="teal" step="2" anim="fly-up">...</FiiGroup>
<FiiGroup title="难信任、难管理" color="purple" step="3" anim="fly-up">...</FiiGroup>
```

| `anim` | Slidev Preview | PowerPoint OOXML (`<p:timing>`) | Best For |
|---|---|---|---|
| `fade` (default) | Opacity 0 → 1 | Entrance Fade (`presetID=10`) | General cards, panels, callouts |
| `fly-up` | Opacity + gentle 22px rise | Fade + subtle 2.5% upward float | Columns, KPI cards, problem groups |
| `wipe` | Left-to-right clip reveal | Entrance Wipe Right (`presetID=22`) | Flow steps, Gantt bars, architecture layers |

## 3. Restraint Rules (Avoid Animation Fatigue)

1. **Maximum 3–4 click steps per slide.** Group related cards under the same `step` number (e.g. two rows with `step="1"` enter together on one click) instead of making the presenter click 12 times.
2. **Never animate the cover, title, subtitle, or footer.** Title and subtitle should always appear immediately when entering a slide.
3. **Export static override**: Pass `--no-animations` to `scripts/ppt export` (or set `animations: none` in `deck.yaml`) whenever a completely static handout version is needed.

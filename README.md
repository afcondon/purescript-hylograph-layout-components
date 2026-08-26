# purescript-hylograph-layout-components

Chart components whose geometry comes from a **layout algorithm** rather than
from scale arithmetic over the rows. Sibling to
[`hylograph-components`](https://github.com/afcondon/purescript-hylograph-components),
sharing its `Theme`, `Layout`, `Axis` and `Frame` unchanged.

Live interactive demo can be seen as part of the [suite of Hylograph library demos](https://afcondon.github.io/purescript-hylograph-demos/). Click the screenshot below for the **Layout Components** gallery.

[![Layout Components Demo](https://afcondon.github.io/purescript-hylograph-demos/thumbnails/layout-components.jpg)](https://afcondon.github.io/purescript-hylograph-demos/layout-components/)

## Why a separate package

`hylograph-components` draws everything it can from basic HATS elements plus
scale arithmetic — bars, lines, points, arcs, cells, packed rectangles. That
keeps its dependency footprint to `hylograph-selection` alone.

The moment a chart's positions come out of a `DataViz.Layout.*` algorithm, or
out of a force simulation, it needs `hylograph-layout` (and transitively
`hylograph-graph`), which is a much heavier thing to ask of someone who only
wanted a bar chart. So those charts live here instead.

The split is a packaging decision, not a design one. Everything about how you
*ask for* a chart is identical across the two libraries: a typed `Config`, an
`Encoding` of projections out of your row type, a pure `Input -> Tree`, and a
Halogen component from a single `mkFrame`.

## Status

Early. **Sankey** is implemented and is the reference for the pattern.

Planned, in roughly this order: Sunburst, BubblePack, Dendrogram, Chord,
AdjacencyMatrix, StateDiagram, and a force-directed Network. The layout
primitives for all of them already exist in `hylograph-layout`; see
`docs/ROADMAP.md`.

## Installation

Not yet published. Depend on it by path:

```yaml
extraPackages:
  hylograph-layout-components:
    path: ../purescript-hylograph-layout-components
```

## Sankey

One row of your dataset is one **link** — a source, a target, and a quantity.
Nodes are whatever names the links mention; you never declare them.

```purescript
import Hylograph.Components.Frame (FrameInput)
import Hylograph.Components.Theme (defaultTheme)
import Hylograph.LayoutComponents.Sankey as Sankey

type FlowRow = ( from :: String, to :: String, amount :: Number )

energy :: FrameInput (Sankey.Input Array FlowRow)
energy =
  { containerId: "energy"
  , chart:
      { config: Sankey.config { source: _.from, target: _.to, value: _.amount }
      , dataset:
          [ { from: "Coal", to: "Electricity", amount: 32.0 }
          , { from: "Gas",  to: "Electricity", amount: 41.0 }
          , { from: "Gas",  to: "Heating",     amount: 28.0 }
          , { from: "Electricity", to: "Homes", amount: 51.0 }
          ]
      , theme: defaultTheme
      }
  }

-- in a parent component's render:
_diagram = HH.slot_ (Proxy :: _ "energy") unit Sankey.frame energy
```

Config knobs beyond the shared `layout` / `encoding` / `highlightGroup`:

| Field | Meaning |
|---|---|
| `alignment` | `Justify` (default), `Left`, `Right`, `Center` — where nodes sit when they have slack |
| `nodeWidth`, `nodePadding` | node rectangle width, vertical gap. Defaults 15 and 10, matching d3-sankey |
| `iterations` | relaxation passes. Default 6, also d3's |
| `linkColor` | `FromSource` (default), `FromTarget`, or `Uniform` |
| `linkOpacity` | ribbon fill opacity. Default 0.45 |
| `showLabels`, `labelMinHeight` | suppress labels on nodes too short to carry them |

### Coordinated highlight

Sankey uses the three-way classification the flat charts don't need. Hovering
a node makes its own ribbons `Primary`, its neighbouring nodes `Related`, and
everything else `Dimmed`; hovering a ribbon lights up both its endpoints.

Give a Sankey the same `highlightGroup` as another chart and they coordinate,
exactly as two bar charts do.

**You must supply the CSS.** Neither this library nor `hylograph-components`
ships a stylesheet: hovering assigns `.highlight-primary` / `.highlight-related`
/ `.highlight-dimmed` and leaves presentation to your page. Without rules for
those classes the classification is computed correctly and is invisible. See
the CSS section of the [sibling's README](https://github.com/afcondon/purescript-hylograph-components#you-must-supply-the-css)
for the minimum, and add this for ribbons, which carry a `fill-opacity` of
their own and so need to gain weight rather than merely keep it:

```css
.sankey-link.highlight-primary { fill-opacity: 0.85 !important; }
.sankey-node.highlight-primary { stroke: #111; stroke-width: 1.5px; }
```

### Colour

Node colours come from `theme.categoricalPalette`, by node index.
`DataViz.Layout.Sankey` assigns its own colours during computation; those are
discarded, so a Sankey sits beside a BarChart without a palette clash. There
is no `colors` field on the Config — palette lives in the Theme, here as in
the sibling library.

## Documentation

- `AUTHORING.md` — the template for adding a preset here, and what differs
  from the sibling's template.
- `docs/ROADMAP.md` — which layout primitive backs which planned chart.

## Part of Hylograph

- **hylograph-layout-components** — layout-driven chart presets (this package)
- **hylograph-components** — chart presets needing only scales and HATS
- **hylograph-layout** — the layout algorithms these charts call
- **hylograph-graph** — graph algorithms and DAG support
- **hylograph-selection** — HATS, scales, shapes
- **hylograph-simulation** — force simulation

## License

MIT

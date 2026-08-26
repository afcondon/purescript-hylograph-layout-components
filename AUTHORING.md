# Authoring a preset for `hylograph-layout-components`

**Read `AUTHORING.md` in `purescript-hylograph-components` first.** Everything
in it applies here: the module template, the `Config` / `Encoding` / `Input`
shape, the `config` smart-constructor, the pure `Input -> Tree` render, the
one-line `frame = mkFrame fooChart`, the rules about Theme owning the palette
and about not adding vendor-named modules.

This file records only what is *different* because a layout algorithm is in
the picture. `Sankey.purs` is the reference implementation.

## What makes a chart belong here rather than there

One test: does computing this chart's geometry require `hylograph-layout` or
`hylograph-simulation`? If yes, it belongs here. If it can be done with
`Hylograph.Scale`, `Hylograph.Shape` and arithmetic, it belongs in the sibling
— even if it feels exotic.

Two charts named in the original proposal, ParallelCoordinates and Radar,
fail this test: they are multi-axis and polar-math respectively, with no
layout dependency. They belong in `hylograph-components`.

## Encoding channels are shaped by the layout's input, not by x and y

The flat charts encode positional channels — x, y, category, value. Here the
`Encoding` mirrors whatever the layout algorithm needs to be told:

- **Link-shaped layouts** (Sankey, Chord, Adjacency): `source`, `target`,
  `value`. One row is one edge.
- **Hierarchy layouts** (Sunburst, Pack, Dendrogram, Tree): a parent/child
  relation, or a `Tree a` outright.

`key` and `tooltip` stay required, as in the sibling. Note *what* they
identify: in Sankey they identify a **link**, because links are the rows.
Nodes are synthesised by the layout and take their identity from their name.

## The `Foldable` contract holds for link-shaped charts, and will not for trees

`Sankey.Input` is `Foldable t => t (Record r)` unchanged, because a Sankey's
data genuinely is a flat list of rows. This was an open question in the
original proposal and the answer, for this half of the library, is that
nothing has to relax.

The hierarchy charts are the ones that will break it. `DataViz.Layout.
Hierarchy.*` consumes `Data.Tree` (rose trees from `tree-rose`), and asking a
caller to hand over a flat row list plus a parent projection, only to rebuild
the tree internally, would be worse than taking the tree. Expect
`Sunburst.Input` to take `Tree (Record r)` and expect that to be fine — the
contract is "the data shape the chart declares", not "always `Foldable`".

Decide this per chart; do not generalise ahead of the second hierarchy chart.

## Colour: discard what the layout assigned

Layout algorithms in `hylograph-layout` compute their own `color` fields
during layout. **Ignore them.** Reassign from `theme.categoricalPalette` so a
chart from this library can sit beside one from the sibling. Sankey does this
by building a name-to-colour `Map` from the palette by node index.

The corollary is the sibling's rule, unchanged: no `colors :: Array String`
on any Config.

## Reach for the richer highlight classes

`HighlightClass` has more constructors than the flat charts use — `Primary`,
`Related`, `Upstream`, `Downstream`, `Dimmed`, `Neutral`. The flat charts only
need `Primary` and `Dimmed`, because a bar has no neighbours.

Charts here usually do have neighbours, and saying so is most of their value.
Sankey classifies a ribbon `Related` when either endpoint is hovered, and a
node `Related` when it shares a link with the hovered node. A dependency graph
would want `Upstream` and `Downstream`.

## Wrap the layout's config, do not re-export it

`DataViz.Layout.Sankey.Types.SankeyConfig` has fields that are ours to decide
rather than the caller's — `extent` is the chart's inner area, and
`linkColorMode` includes a `StaticColor String` that would smuggle a colour
literal past the Theme. So the component's `Config` carries the knobs a chart
author should have (`alignment`, `nodeWidth`, `nodePadding`, `iterations`) and
builds the layout config from them and from `Layout`.

Where the layout's own ADT is exactly right — `Alignment` — re-export it
rather than defining a parallel type:

```purescript
module Hylograph.LayoutComponents.Sankey
  ( module ReExportAlignment
  , ...
  ) where

import DataViz.Layout.Sankey.Types (Alignment(..)) as ReExportAlignment
```

Where it is *nearly* right, define your own — `LinkColor` is
`LinkColorMode` minus the colour literal.

## Simulation-backed charts are not solved yet

`Frame.mkFrame` renders one `Tree` per Input change, which is right for
one-shot layouts. A force-directed `Network` needs a tick loop. That will need
either a `mkSimulationFrame` variant or `Network.frame` doing its own thing
with `hylograph-simulation-halogen`. Do not assume `mkFrame` will stretch.

## Building

From `purescript-hylograph-libs/purescript-hylograph-demos/`:

```
spago build  -p hylograph-demo-layout-components
spago bundle -p hylograph-demo-layout-components
make refresh-layout-components   # rebundle and refresh docs/layout-components
```

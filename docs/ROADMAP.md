# Roadmap — which layout primitive backs which chart

Inherited from `hylograph-components/docs/SIBLING-LIBRARY.md`, which proposed
this library, and corrected where scaffolding it taught us something.

## Shipped

| Preset | Layout primitive | Notes |
|---|---|---|
| `Sankey` | `DataViz.Layout.Sankey.Compute` | Reference implementation. Acyclic path only — see below. |

## Next, in recommended order

| Preset | Layout primitive | Why this order |
|---|---|---|
| `Sunburst` | `DataViz.Layout.Hierarchy.Partition` | First hierarchy chart, so it is where the `Tree a` input question gets settled. Pairs with `Hylograph.Shape.Arc`, already used by the sibling's PieChart. |
| `BubblePack` | `DataViz.Layout.Hierarchy.Pack` | Same input shape as Sunburst; cheap once that is decided. |
| `Dendrogram` | `DataViz.Layout.Hierarchy.Tree` + `Cluster` | Two layout variants — fixed depth vs equal leaves — which is a Config field, not two modules. |
| `Chord` | `DataViz.Layout.Chord` | Link-shaped like Sankey, so it reuses this module's Encoding directly. |
| `AdjacencyMatrix` | `DataViz.Layout.Adjacency.Layout` | Link-shaped. Closest thing here to the sibling's Heatmap. |
| `StateDiagram` | `DataViz.Layout.StateMachine.Layout` | Has a tree projection as of layout's `c2f6902`. Glassbox is a real consumer. |
| `RadialCluster` | `DataViz.Layout.Hierarchy.EdgeBundle.RadialCluster` | Wants Dendrogram's input decision made first. |
| `Network` | `hylograph-simulation` | Last, because it is the one that needs a Frame that ticks. |

## Not moving here after all

**ParallelCoordinates** and **Radar** were listed as candidates in the
original proposal with a note to revisit. Revisited: neither has a layout
dependency — one is multi-axis, the other is polar math over the rows. They
belong in `hylograph-components`.

**Treemap** stays in the sibling too. The proposal floated rewriting it
against `DataViz.Layout.Hierarchy.Treemap`; the flat-data case it serves is
simple enough that taking on `hylograph-layout` for it would be a bad trade.
A *hierarchical* treemap here, as a distinct preset, is fine when someone
wants one.

## Known gaps in Sankey

- **Cyclic flows render as acyclic.** `computeLayoutWithConfig` returns a
  `cycleAnalysis`, and `DataViz.Layout.Sankey.Types.classifyLayout` sorts a
  result into `AcyclicLayout` / `EndCyclicLayout` / interior-cyclic cases. The
  layout gallery demo renders the end-cyclic case properly, with faded
  predecessor and successor copies and back-edge ribbons at both junctions.
  This component ignores all of it and draws every result as acyclic, so a
  dataset with back-edges is drawn misleadingly rather than wrongly-but-
  visibly. Lifting the gallery's `renderEndCyclic` in here is the single
  biggest correctness gap.
- **`Center` alignment is exposed but untested.** It comes free from
  re-exporting `Alignment`; nothing in the demo exercises it.
- **Link lookup is linear.** `rowFor` scans the row array per ribbon to
  recover the caller's tooltip, so drawing is O(links²). Fine at the scale a
  Sankey is readable at — tens of links — and worth indexing if that ever
  stops being true.
- **No node-value strategy knob.** The layout offers `NodeValueStrategy`
  (`sankeyNodeValue`, `constantNodeValue`, `bottleneckNodeValue`,
  `maxNodeValue`) and the gallery demos the comparison as small multiples.
  The component always uses the default.

## Publishability

This package builds against the **registry alone** — `hylograph-components`
0.1.0, `hylograph-layout` 0.3.0 and `hylograph-graph` 0.3.0, all carried by
package set 80.8.0, with no `extraPackages` at all. Verified 2026-08-26 by
stripping the workspace block and building.

That is worth knowing because the first draft of this package's `spago.yaml`
pinned layout and graph to sibling checkouts, with a comment asserting both
were load-bearing. They were not. The reasoning was carried over from the
demos workspace, where the *state-machine* demo genuinely does need a
`hylograph-layout` newer than its tag — but that need comes from
`DataViz.Layout.StateMachine.Tree` consuming `Data.Graph.InducedTree`, and
nothing on Sankey's path goes near either.

So nothing blocks a publish except the decision to make one.

## Open question inherited from the proposal

**Package naming.** `hylograph-layout-components` is long. The proposal
floated `hylograph-compositions` and `hylograph-layout-charts`. Nothing is
published yet, so this is still free to change; it stops being free at the
first `spago publish`.

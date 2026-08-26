-- | Sankey diagram component.
-- |
-- | Flow between named nodes: each row of the dataset is one **link** —
-- | a source, a target, and a quantity — and the nodes are whatever names
-- | those links mention. Node positions and ribbon geometry come from
-- | `DataViz.Layout.Sankey`, which is the whole reason this component lives
-- | in the sibling library rather than in `hylograph-components`.
-- |
-- | The `Foldable t => t (Record r)` contract survives intact here, because
-- | a Sankey's data really is a flat list of rows. The hierarchy charts
-- | (sunburst, dendrogram, pack) will not be so lucky — they want a `Tree a`
-- | — so treat this module as the reference for the *link-shaped* half of
-- | this library only.
-- |
-- | Colour is the Theme's, not the layout's. `DataViz.Layout.Sankey` assigns
-- | its own node colours during computation; those are discarded and
-- | reassigned from `theme.categoricalPalette` so a Sankey sits beside a
-- | BarChart without a palette clash.
module Hylograph.LayoutComponents.Sankey
  ( module ReExportAlignment
  , LinkColor(..)
  , Encoding
  , Config
  , Input
  , config
  , sankey
  , frame
  ) where

import Prelude

import Data.Array as Array
import Data.Foldable (class Foldable)
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Tuple (Tuple(..))
import Effect.Aff.Class (class MonadAff)
import Halogen as H
import Hylograph.Components.Frame (FrameInput, mkFrame)
import Hylograph.Components.Layout (Layout, defaultLayout, innerHeight, innerWidth)
import Hylograph.Components.Theme (Theme)
import Hylograph.HATS
  ( Tree
  , HighlightClass(..)
  , TooltipTrigger(..)
  , elem
  , onCoordinatedHighlightWithTooltip
  , siblings
  , staticNum
  , staticStr
  , withBehaviors
  )
import Hylograph.Internal.Element.Types (ElementType(..))
import DataViz.Layout.Sankey.Compute (computeLayoutWithConfig)
import DataViz.Layout.Sankey.Path (findNode, generateLinkPath)
import DataViz.Layout.Sankey.Types (Alignment(..)) as ReExportAlignment
import DataViz.Layout.Sankey.Types
  ( Alignment(..)
  , LinkCSVRow
  , SankeyLink
  , SankeyNode
  , defaultSankeyConfig
  )

-- | Where a ribbon takes its colour from.
-- |
-- | Not `DataViz.Layout.Sankey.Types.LinkColorMode`: that one includes a
-- | `StaticColor String`, and a colour literal on a Config is exactly what
-- | the Theme exists to prevent. `Uniform` here means `theme.markFill`.
data LinkColor
  = FromSource
  | FromTarget
  | Uniform

derive instance eqLinkColor :: Eq LinkColor

-- | Channels. One row is one link.
-- |
-- | `key` and `tooltip` identify and describe a **link**; nodes derive their
-- | own identity from their name, since they are synthesised by the layout
-- | rather than supplied by the caller.
type Encoding r =
  { source :: Record r -> String
  , target :: Record r -> String
  , value :: Record r -> Number
  , key :: Record r -> String
  , tooltip :: Record r -> String
  }

type Config r =
  { layout :: Layout
  , encoding :: Encoding r
  , highlightGroup :: Maybe String
  , alignment :: Alignment
  , nodeWidth :: Number
  , nodePadding :: Number
  , iterations :: Int
  , linkColor :: LinkColor
  , linkOpacity :: Number
  , showLabels :: Boolean
  , labelMinHeight :: Number
  }

type Input t r =
  { config :: Config r
  , dataset :: t (Record r)
  , theme :: Theme
  }

-- | Smart-constructor with reasonable defaults.
-- |
-- | Caller supplies the three projections the chart cannot guess. `key`
-- | defaults to `"<source>-><target>"`, which is the link's identity for
-- | coordinated hover; `tooltip` to `"<source> -> <target>: <value>"`.
-- |
-- | `nodeWidth`, `nodePadding` and `iterations` match D3's defaults, as
-- | `DataViz.Layout.Sankey` does — a Sankey drawn here and one drawn by
-- | d3-sankey from the same data should land in the same places.
config
  :: forall r
   . { source :: Record r -> String
     , target :: Record r -> String
     , value :: Record r -> Number
     }
  -> Config r
config enc =
  { layout: defaultLayout
  , encoding:
      { source: enc.source
      , target: enc.target
      , value: enc.value
      , key: \row -> enc.source row <> "->" <> enc.target row
      , tooltip: \row ->
          enc.source row <> " → " <> enc.target row <> ": " <> show (enc.value row)
      }
  , highlightGroup: Nothing
  , alignment: Justify
  , nodeWidth: 15.0
  , nodePadding: 10.0
  , iterations: 6
  , linkColor: FromSource
  , linkOpacity: 0.45
  , showLabels: true
  , labelMinHeight: 10.0
  }

-- | Build a HATS `Tree` for this Sankey.
sankey
  :: forall t r
   . Foldable t
  => Input t r
  -> Tree
sankey input =
  let
    cfg = input.config
    theme = input.theme
    enc = cfg.encoding
    m = cfg.layout.margin
    innerW = innerWidth cfg.layout
    innerH = innerHeight cfg.layout

    rows :: Array (Record r)
    rows = Array.fromFoldable input.dataset

    -- A link with no flow has no ribbon; the layout's relaxation divides by
    -- node value, so zero-valued links are dropped rather than drawn flat.
    positive = Array.filter (\r -> enc.value r > 0.0) rows

    -- `DataViz.Layout.Sankey` speaks `LinkCSVRow` — the name is historical,
    -- it is just a source/target/value triple and owes nothing to CSV.
    links :: Array LinkCSVRow
    links = positive # map \r ->
      { s: enc.source r, t: enc.target r, v: enc.value r }

    layoutConfig =
      (defaultSankeyConfig innerW innerH)
        { alignment = cfg.alignment
        , nodeWidth = cfg.nodeWidth
        , nodePadding = cfg.nodePadding
        , iterations = cfg.iterations
        }

    result = computeLayoutWithConfig links layoutConfig

    -- Palette by node index, so colours are stable for a given dataset and
    -- come from the Theme rather than from the layout's own assignment.
    palette = theme.categoricalPalette

    colorAt :: Int -> String
    colorAt i =
      if Array.null palette then theme.markFill
      else fromMaybe theme.markFill (Array.index palette (i `mod` Array.length palette))

    nodeColors :: Map String String
    nodeColors = Map.fromFoldable $
      Array.mapWithIndex (\i n -> Tuple n.name (colorAt i)) result.nodes

    colorOf :: String -> String
    colorOf name = fromMaybe theme.markFill (Map.lookup name nodeColors)

    -- Row lookup by link identity, so a ribbon can reach the caller's
    -- `tooltip` projection. The layout hands back its own link records; the
    -- original rows are what carry the user's prose.
    rowFor :: String -> String -> Maybe (Record r)
    rowFor s t =
      Array.find (\r -> enc.source r == s && enc.target r == t) positive

    nameOf ix = map _.name (findNode result.nodes ix)

    fontSize = max 9.0 (min 13.0 theme.axisFontSize)

    -- ---------------------------------------------------------------------
    -- Ribbons
    -- ---------------------------------------------------------------------

    mkLink :: SankeyLink -> Maybe Tree
    mkLink link = do
      sourceName <- nameOf link.sourceIndex
      targetName <- nameOf link.targetIndex
      let
        row = rowFor sourceName targetName
        identify = case row of
          Just r -> enc.key r
          Nothing -> sourceName <> "->" <> targetName
        content = case row of
          Just r -> enc.tooltip r
          Nothing -> sourceName <> " → " <> targetName
        fill = case cfg.linkColor of
          FromSource -> colorOf sourceName
          FromTarget -> colorOf targetName
          Uniform -> theme.markFill
        -- A ribbon is Related when either of its endpoints is the hovered
        -- thing. This is the whole point of a Sankey: hover a node and its
        -- flows light up in both directions.
        classify hovered =
          if hovered == identify then Primary
          else if hovered == sourceName || hovered == targetName then Related
          else Dimmed
      pure $ withBehaviors
        [ onCoordinatedHighlightWithTooltip
            { identify
            , classify
            , group: cfg.highlightGroup
            , tooltip: Just
                { content
                , showWhen: OnHover
                , borderColor: Nothing
                }
            }
        ] $
        elem Path
          [ staticStr "d" (generateLinkPath result.nodes link)
          , staticStr "fill" fill
          , staticNum "fill-opacity" cfg.linkOpacity
          , staticStr "stroke" "none"
          , staticStr "class" "sankey-link"
          ] []

    -- ---------------------------------------------------------------------
    -- Nodes
    -- ---------------------------------------------------------------------

    mkNode :: SankeyNode -> Tree
    mkNode node =
      let
        w = node.x1 - node.x0
        h = node.y1 - node.y0
        fill = colorOf node.name
        classify hovered =
          if hovered == node.name then Primary
          else if touches node.name hovered then Related
          else Dimmed
        rect = withBehaviors
          [ onCoordinatedHighlightWithTooltip
              { identify: node.name
              , classify
              , group: cfg.highlightGroup
              , tooltip: Just
                  { content: node.name <> ": " <> show node.value
                  , showWhen: OnHover
                  , borderColor: Nothing
                  }
              }
          ] $
          elem Rect
            [ staticNum "x" node.x0
            , staticNum "y" node.y0
            , staticNum "width" w
            , staticNum "height" h
            , staticStr "fill" fill
            , staticStr "class" "sankey-node"
            ] []
        -- Labels sit outside the node, flipping side at the midline so they
        -- stay inside the frame at both extremes.
        pastMiddle = node.x0 > innerW / 2.0
        label =
          elem Text
            [ staticNum "x" (if pastMiddle then node.x0 - 6.0 else node.x1 + 6.0)
            , staticNum "y" (node.y0 + h / 2.0 + fontSize / 3.0)
            , staticStr "text-anchor" (if pastMiddle then "end" else "start")
            , staticNum "font-size" fontSize
            , staticStr "fill" theme.axisTextColor
            , staticStr "font-family" theme.fontFamily
            , staticStr "pointer-events" "none"
            , staticStr "textContent" node.name
            , staticStr "class" "sankey-node-label"
            ] []
      in
        if cfg.showLabels && h >= cfg.labelMinHeight
          then siblings [ rect, label ]
          else rect

    -- Is `name` an endpoint of a link whose other endpoint is `hovered`?
    -- Used so hovering a node relates its neighbours, not just its ribbons.
    touches :: String -> String -> Boolean
    touches name hovered =
      Array.any
        (\r ->
          (enc.source r == name && enc.target r == hovered)
            || (enc.target r == name && enc.source r == hovered))
        positive

    ribbons = Array.mapMaybe mkLink result.links
    nodes = map mkNode result.nodes
  in
    elem SVG
      [ staticNum "width" cfg.layout.width
      , staticNum "height" cfg.layout.height
      , staticStr "class" "sankey"
      , staticStr "style" ("background:" <> theme.background)
      ]
      [ elem Group
          [ staticStr "transform"
              ("translate(" <> show m.left <> "," <> show m.top <> ")")
          ]
          -- Ribbons first so nodes and labels sit on top of them.
          [ siblings (ribbons <> nodes) ]
      ]

frame
  :: forall query output t r m
   . MonadAff m
  => Foldable t
  => H.Component query (FrameInput (Input t r)) output m
frame = mkFrame sankey

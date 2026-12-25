defmodule GigSketch.SketchCallout do
  @moduledoc false

  # Sketched callouts, a geom of gig_sketch's own, since Giggly draws none like them: each row its
  # `label` in a box drawn by hand round its `x` and `y`, with a leader to its `xend` and `yend`
  # where it has both, as ggsketch 2.0.0's `GeomSketchCallout` draws them, from what its drawings
  # show. It places each row's centre and target through the panel and lays its label out with
  # Giggly's text (`Giggly.Geom.Text.label_boxes/3`), centred, in the row's colour and alpha, its
  # `size` and `family`, and hands them, with each row's looks, to a drawing (`GigSketch.Callouts`)
  # that works out each box, leader and head in points once the panel's size is known.
  #
  # A row missing its centre or its label draws nothing, as ggsketch drops it; one missing either
  # end of its target draws no leader. Its looks are ggsketch's: black, filled white, 0.5 mm wide,
  # labels 3.88 mm high in the default family, its strokes bowed 0.6, each row in its own colour,
  # fill, alpha and width. Its legend key, shown only when `show_legend:` asks, is ggsketch's: a
  # square drawn by hand a tenth in from the key's edges, hatched in the fill.

  use Giggly.Geom

  alias Giggly.DataFrame
  alias Giggly.Geom
  alias Giggly.Geom.{Context, Mark}
  alias GigSketch.{Callouts, Heads, KeySquare, Sketch, SketchGeom}

  # A line width in millimetres as Giggly writes it in points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72
  @points_per_millimetre 72 / 25.4
  @leaders [:straight, :elbow, :curved]
  # The key's hachure's gap in points.
  @key_gap 0.22 * 72
  # The colour a label missing its own is measured in; it draws nothing.
  @unseen_label "#000000"

  @enforce_keys [:sketch, :callout]
  defstruct @enforce_keys

  @opaque t :: %__MODULE__{sketch: Sketch.t(), callout: Callouts.callout()}

  @impl Giggly.Geom
  def options,
    do: SketchGeom.hand_options(:stroked, [roughness: 1, bowing: 0.6], false) ++ callout_options()

  # The options of the callout's own, beside the hand's.
  @doc false
  @spec callout_options() :: keyword()
  def callout_options do
    [
      padding: [
        type: {:custom, SketchGeom, :validate_non_negative, []},
        default: 0.06 * 25.4,
        doc: "How far each box reaches past its label on every side, in millimetres, 0 or more."
      ],
      corner_radius: [
        type: {:custom, SketchGeom, :validate_share, []},
        default: 0.3,
        doc:
          "How round each box's corners are, from 0, square, to 1: each corner a quarter of " <>
            "an ellipse that share of half the box's width across and of half its height up."
      ],
      leader: [
        type: {:in, @leaders},
        default: :straight,
        doc:
          "How each leader runs from its box to its target: `:straight`; `:elbow`, across " <>
            "and then up or down; or `:curved`, bent by `curvature:`."
      ],
      curvature: [
        type: {:custom, SketchGeom, :validate_number, []},
        default: 0.3,
        doc:
          "How far a curved leader bends: its middle moved across it by half this share of " <>
            "its length, to its left for a positive number."
      ]
    ] ++ Heads.options("4.6")
  end

  @impl Giggly.Geom
  def new(options) do
    callout =
      options
      |> Heads.new()
      |> Map.merge(%{
        padding: Keyword.fetch!(options, :padding) * @points_per_millimetre,
        leader: Keyword.fetch!(options, :leader),
        curvature: Keyword.fetch!(options, :curvature)
      })

    sketch = %{
      SketchGeom.sketch(options)
      | fill_style: :solid,
        corner_radius: Keyword.fetch!(options, :corner_radius)
    }

    %__MODULE__{sketch: sketch, callout: callout}
  end

  @impl Giggly.Geom
  def accepted_aesthetics(_geom),
    do:
      [:x, :y, :xend, :yend, :label, :alpha, :color, :fill, :family, :group, :linewidth] ++
        [:size]

  @impl Giggly.Geom
  def required_aesthetics(_geom), do: [:x, :y, :label]

  @impl Giggly.Geom
  def numeric_aesthetics(_geom), do: []

  @impl Giggly.Geom
  def written_aesthetics(_geom), do: []

  # ggsketch's, in the theme's ink, filled with its paper: 0.5 mm wide, labels 3.88 mm high in the default family, no
  # target.
  @impl Giggly.Geom
  def default_aesthetics(_geom, element),
    do: [
      color: element.ink,
      fill: element.paper,
      linewidth: 0.5,
      alpha: nil,
      size: 3.88,
      family: "",
      xend: nil,
      yend: nil
    ]

  @impl Giggly.Geom
  def setup_data(_geom, frame, _axis_types), do: frame

  # Each row's centre and target placed in the panel, its label laid out centred there by
  # Giggly's text, and its looks, handed to the drawing; a row missing its label draws nothing,
  # and one missing its target no leader. As ggsketch draws them, a row missing its colour keeps
  # its box's fill, its strokes and label unseen, and one missing its width keeps its fill and
  # label, its leader, head and outline undrawn.
  @impl Giggly.Geom
  def draw_panel(geom, frame, context) do
    centres = placed(context, DataFrame.pull(frame, :x), DataFrame.pull(frame, :y))
    targets = placed(context, DataFrame.pull(frame, :xend), DataFrame.pull(frame, :yend))
    colors = DataFrame.pull(frame, :color)
    alphas = DataFrame.pull(frame, :alpha)
    fills = DataFrame.pull(frame, :fill)

    looks =
      Enum.zip_with(
        [colors, alphas, fills, DataFrame.pull(frame, :linewidth)],
        fn [color, alpha, fill, width] ->
          stroke = if is_number(width), do: color || :none, else: :none

          %{
            color: Mark.hex(stroke),
            opacity: Mark.opacity(stroke, alpha),
            fill: Mark.hex(fill || :none),
            fill_opacity: Mark.opacity(fill || :none, alpha),
            width: if(is_number(width), do: width * @line_points_per_millimetre, else: 0.0)
          }
        end
      )

    callouts =
      [centres, targets, looks, labels(frame, context)]
      |> Enum.zip_with(fn [centre, target, look, label] ->
        Map.merge(look, %{centre: centre, target: target, label: label})
      end)
      |> Enum.reject(fn callout -> callout.label == :none end)

    [%Callouts{callouts: callouts, callout: geom.callout, sketch: geom.sketch}]
  end

  # The places as `{x, y}` pairs in the panel's units, `:none` where either is missing.
  defp placed(context, xs, ys) do
    frame = DataFrame.new(x: Enum.map(xs, &float/1), y: Enum.map(ys, &float/1))
    placed = Context.transform(context, frame)

    Enum.zip_with(DataFrame.pull(placed, :x), DataFrame.pull(placed, :y), fn x, y ->
      if is_number(x) and is_number(y), do: {x, y}, else: :none
    end)
  end

  defp float(value) when is_number(value), do: value * 1.0
  defp float(_missing), do: nil

  # Each row's label as Giggly's text lays it out, centred at the row's place: its half width
  # and half height in points and what draws it; `:none` for a row with no label or no place. A
  # label missing its colour is measured as if it had one, since its box still shows, and drawn
  # by nothing.
  defp labels(frame, context) do
    rows = DataFrame.row_count(frame)
    colors = DataFrame.pull(frame, :color)

    text_frame =
      DataFrame.new(
        x: DataFrame.pull(frame, :x),
        y: DataFrame.pull(frame, :y),
        label: DataFrame.pull(frame, :label),
        angle: List.duplicate(0.0, rows),
        color: Enum.map(colors, fn color -> color || @unseen_label end),
        alpha: DataFrame.pull(frame, :alpha),
        size: DataFrame.pull(frame, :size),
        family: DataFrame.pull(frame, :family),
        hjust: List.duplicate(0.5, rows),
        vjust: List.duplicate(0.5, rows),
        fontface: List.duplicate(:plain, rows),
        lineheight: List.duplicate(1.2, rows)
      )

    Geom.Text
    |> Geom.new([])
    |> Geom.Text.label_boxes(text_frame, context)
    |> Enum.zip_with(colors, fn
      :none, _color ->
        :none

      %{box: {left, bottom, right, top}, primitives: primitives}, color ->
        %{
          half: {(right - left) / 2, (top - bottom) / 2},
          primitives: if(is_nil(color), do: [], else: primitives)
        }
    end)
  end

  # ggsketch's key (`GigSketch.KeySquare`): a square drawn by hand with the layer's strokes,
  # hatched in the fill 0.22 in apart, outlined solid in the colour, both at the alpha.
  @impl Giggly.Geom
  def draw_key(geom, key, _context) do
    color = Map.fetch!(key, :color) || :none
    fill = Map.fetch!(key, :fill) || :none
    alpha = Map.fetch!(key, :alpha)

    [
      %KeySquare{
        fill: Mark.hex(fill),
        fill_opacity: Mark.opacity(fill, alpha),
        color: Mark.hex(color),
        color_opacity: Mark.opacity(color, alpha),
        stroke_width: millimetres(Map.fetch!(key, :linewidth)) * @line_points_per_millimetre,
        sketch: %{geom.sketch | fill_style: :hachure, hachure_gap: @key_gap, corner_radius: 0}
      }
    ]
  end

  # As ggplot2 sizes a key whose drawing names no size: its label's size and its line's width
  # together, each in millimetres, a missing one 0.
  @impl Giggly.Geom
  def key_size(_geom, key, _context) do
    side =
      (millimetres(Map.fetch!(key, :size)) + millimetres(Map.fetch!(key, :linewidth))) *
        @points_per_millimetre

    {side, side}
  end

  defp millimetres(value) when is_number(value), do: value
  defp millimetres(_missing), do: 0.0
end

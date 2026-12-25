defmodule GigSketch.SketchBracket do
  @moduledoc false

  # Sketched brackets, a geom of gig_sketch's own, since Giggly draws none like them: each row a
  # bracket across its `xmin` to its `xmax` at its `y`, its two tips running down from its ends,
  # as ggsketch 2.0.0's `GeomSketchBracket` draws them, from what its drawings show. It places
  # each row's two ends through the panel and hands them, with each row's looks, to a drawing
  # (`GigSketch.Brackets`) that adds the tips, `tip_length:` of the panel's height down the page
  # whichever way the y scale runs, once the panel's size is known, and hands the bracket to the
  # sketch.
  #
  # A row's `label`, where it has one, is laid out by Giggly's text
  # (`Giggly.Geom.Text.label_boxes/3`) at its `xmin` and `y`, centred across and set `label_vjust:`
  # up, in the row's colour and alpha, its `size` and `family`, and moved by the drawing half way
  # to its `xmax`, so it sits over the bracket's middle in the panel whatever the coordinate
  # system, as ggsketch sets it.
  #
  # Its looks are ggsketch's: black, 0.5 mm wide, solid, labels 3.88 mm high in the default
  # family, each row in its own colour, alpha, width and line type. Its legend key is the arrow's
  # wavy line drawn by hand (`GigSketch.KeyWave`), as ggsketch's is.

  use Giggly.Geom

  alias Giggly.DataFrame
  alias Giggly.Geom
  alias Giggly.Geom.{Context, Mark}
  alias GigSketch.{Brackets, KeyWave, Sketch, SketchGeom}

  # A line width in millimetres as Giggly writes it in points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72
  @points_per_millimetre 72 / 25.4

  @enforce_keys [:sketch, :tip_length, :label_vjust]
  defstruct @enforce_keys

  @opaque t :: %__MODULE__{sketch: Sketch.t(), tip_length: number(), label_vjust: number()}

  @impl Giggly.Geom
  def options,
    do:
      SketchGeom.hand_options(:stroked, [roughness: 0.8, bowing: 0.4], false) ++ bracket_options()

  # The options of the bracket's own, beside the hand's.
  @doc false
  @spec bracket_options() :: keyword()
  def bracket_options do
    [
      tip_length: [
        type: {:custom, SketchGeom, :validate_number, []},
        default: 0.02,
        doc:
          "How far each tip runs down the page from the bracket's ends, as a share of the " <>
            "panel's height; a negative one runs up."
      ],
      label_vjust: [
        type: {:custom, SketchGeom, :validate_number, []},
        default: -0.35,
        doc:
          "Where each label sits up or down from its bracket, as text's `vjust` sets it: below " <>
            "0 above the bracket, 1 below it."
      ]
    ]
  end

  @impl Giggly.Geom
  def new(options) do
    %__MODULE__{
      sketch: SketchGeom.sketch(options),
      tip_length: Keyword.fetch!(options, :tip_length),
      label_vjust: Keyword.fetch!(options, :label_vjust)
    }
  end

  @impl Giggly.Geom
  def accepted_aesthetics(_geom),
    do:
      [:xmin, :xmax, :y, :label, :alpha, :color, :family, :group, :linetype, :linewidth] ++
        [:size]

  @impl Giggly.Geom
  def required_aesthetics(_geom), do: [:xmin, :xmax, :y]

  @impl Giggly.Geom
  def numeric_aesthetics(_geom), do: []

  @impl Giggly.Geom
  def written_aesthetics(_geom), do: []

  # ggsketch's, in the theme's ink: 0.5 mm wide, solid, labels 3.88 mm high in the default family.
  @impl Giggly.Geom
  def default_aesthetics(_geom, element),
    do: [
      color: element.ink,
      linewidth: 0.5,
      linetype: {},
      alpha: nil,
      size: 3.88,
      family: "",
      label: nil
    ]

  @impl Giggly.Geom
  def setup_data(_geom, frame, _axis_types), do: frame

  # Each row's two ends placed in the panel, with its looks, and its label laid out by Giggly's
  # text, handed to the drawing; a row missing an end draws nothing, one missing its width its
  # label alone, as ggsketch draws them, and one missing its line type its label alone too, where
  # ggsketch stops with an error.
  @impl Giggly.Geom
  def draw_panel(geom, frame, context) do
    ys = DataFrame.pull(frame, :y)
    lefts = placed(context, DataFrame.pull(frame, :xmin), ys)
    rights = placed(context, DataFrame.pull(frame, :xmax), ys)
    colors = Enum.map(DataFrame.pull(frame, :color), fn color -> Mark.hex(color || :none) end)

    opacities =
      Enum.zip_with(DataFrame.pull(frame, :color), DataFrame.pull(frame, :alpha), fn color,
                                                                                     alpha ->
        Mark.opacity(color || :none, alpha)
      end)

    widths = DataFrame.pull(frame, :linewidth)

    dashes =
      Enum.zip_with(DataFrame.pull(frame, :linetype), widths, fn linetype, width ->
        Mark.line_dashes(linetype, millimetres(width))
      end)

    labels = labels(geom, frame, context)

    brackets =
      [lefts, rights, colors, opacities, widths, dashes, labels]
      |> Enum.zip_with(fn [left, right, color, opacity, width, dashes, label] ->
        %{
          left: left,
          right: right,
          color: color,
          opacity: opacity,
          width: if(is_number(width), do: width * @line_points_per_millimetre, else: :none),
          dashes: dashes,
          label: label
        }
      end)
      |> Enum.reject(fn bracket -> bracket.left == :none or bracket.right == :none end)

    [%Brackets{brackets: brackets, tip_length: geom.tip_length, sketch: geom.sketch}]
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

  # Each row's label as Giggly's text lays it out at the bracket's `xmin` and `y`, centred across
  # and set `label_vjust:` up; `:none` for a row with no label or an empty one.
  defp labels(geom, frame, context) do
    rows = DataFrame.row_count(frame)

    text_frame =
      DataFrame.new(
        x: DataFrame.pull(frame, :xmin),
        y: DataFrame.pull(frame, :y),
        label: DataFrame.pull(frame, :label),
        angle: List.duplicate(0.0, rows),
        color: DataFrame.pull(frame, :color),
        alpha: DataFrame.pull(frame, :alpha),
        size: DataFrame.pull(frame, :size),
        family: DataFrame.pull(frame, :family),
        hjust: List.duplicate(0.5, rows),
        vjust: List.duplicate(geom.label_vjust, rows),
        fontface: List.duplicate(:plain, rows),
        lineheight: List.duplicate(1.2, rows)
      )

    Geom.Text
    |> Geom.new([])
    |> Geom.Text.label_boxes(text_frame, context)
    |> Enum.map(fn
      :none -> :none
      box -> box.primitives
    end)
  end

  @impl Giggly.Geom
  def draw_key(geom, key, _context) do
    width = key |> Map.fetch!(:linewidth) |> millimetres()
    color = Mark.hex(Map.fetch!(key, :color) || :none)

    [
      %KeyWave{
        color: color,
        opacity: Mark.opacity(Map.fetch!(key, :color) || :none, Map.get(key, :alpha)),
        stroke_width: width * @line_points_per_millimetre,
        dashes: Mark.line_dashes(Map.fetch!(key, :linetype), width),
        sketch: geom.sketch
      }
    ]
  end

  # A width or size in millimetres, a missing one 0.
  defp millimetres(value) when is_number(value), do: value
  defp millimetres(_missing), do: 0.0

  # The room a key needs either way: its label's size and its line's width together, as ggplot2
  # sizes a key whose drawing names no size of its own.
  @impl Giggly.Geom
  def key_size(_geom, key, _context) do
    side =
      (millimetres(Map.fetch!(key, :size)) + millimetres(Map.fetch!(key, :linewidth))) *
        @points_per_millimetre

    {side, side}
  end
end

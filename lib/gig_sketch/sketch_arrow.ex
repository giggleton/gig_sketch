defmodule GigSketch.SketchArrow do
  @moduledoc false

  # Sketched arrows, a geom of gig_sketch's own, since Giggly draws none like them: each row an
  # arrow from its `x` and `y` to its `xend` and `yend`, bent and headed as ggsketch 2.0.0's
  # `GeomSketchArrow` draws them, from what its drawings show. It places each row's tail and tip
  # through the panel and hands them, with each row's looks, to a drawing (`GigSketch.Arrows`)
  # that bends the shaft and works out the heads in points once the panel's size is known, then
  # hands them to the sketch.
  #
  # A row's `label`, where it has one, is set at its tail by Giggly's text
  # (`Giggly.Geom.Text.label_boxes/3`), justified away from the arrow along each axis it runs, in
  # the row's colour and alpha, its `size` and `family`, and moved back from the tail by
  # `label_gap:` of the panel's width and height once the drawing knows them, as ggsketch sets
  # its label `label_gap` of the panel back from the tail.
  #
  # Its looks are ggsketch's: black, 0.5 mm wide, labels 3.88 mm high in the default family, each
  # row in its own colour, alpha and width. A line type may be mapped but is never drawn, as
  # ggsketch draws every shaft solid; its legend key, a wavy line drawn by hand
  # (`GigSketch.KeyWave`), is drawn in it, as ggsketch's is.

  use Giggly.Geom

  alias Giggly.DataFrame
  alias Giggly.Geom
  alias Giggly.Geom.{Context, Mark}
  alias GigSketch.{Arrows, KeyWave, Sketch, SketchGeom}

  # A line width in millimetres as Giggly writes it in points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72
  @points_per_millimetre 72 / 25.4
  @heads [:triangle_open, :triangle_filled, :barb, :fishtail, :dot, :bar]

  @enforce_keys [:sketch, :arrow]
  defstruct @enforce_keys

  @opaque t :: %__MODULE__{sketch: Sketch.t(), arrow: Arrows.arrow()}

  @impl Giggly.Geom
  def options, do: SketchGeom.hand_options(:stroked, [roughness: 1], false) ++ arrow_options()

  # The options of the arrow's own, beside the hand's.
  @doc false
  @spec arrow_options() :: keyword()
  def arrow_options do
    [
      curvature: [
        type: {:custom, __MODULE__, :validate_curvature, []},
        default: :auto,
        doc:
          "How far each arrow bends, or `:auto`: its middle moved across it by half this " <>
            "share of its length, to its left for a positive number; `:auto` bends each 0.3 " <>
            "to its left where it runs right, to its right where it runs left, and to its " <>
            "left where it runs straight up or down."
      ],
      arrow_head: [
        type: {:in, @heads},
        default: :triangle_open,
        doc:
          "The head: `:triangle_open`, two strokes; `:triangle_filled`; `:barb`, a kite; " <>
            "`:fishtail`, a triangle notched at its back; `:dot`; or `:bar`, a stroke across."
      ],
      arrow_length: [
        type: {:custom, SketchGeom, :validate_gap, []},
        default: :auto,
        doc:
          "Each head's length in millimetres, above 0, or `:auto`, 22% of its arrow's " <>
            "length between about 1.8 and 5.1 mm."
      ],
      arrow_angle: [
        type: {:custom, SketchGeom, :validate_number, []},
        default: 25,
        doc: "The angle in degrees between each side of a head and its shaft."
      ],
      ends: [
        type: {:in, [:last, :first, :both]},
        default: :last,
        doc: "Which ends take a head: `:last`, at `xend` and `yend`; `:first`; or `:both`."
      ],
      label_gap: [
        type: {:custom, SketchGeom, :validate_number, []},
        default: 0.012,
        doc:
          "How far each label is set back from its arrow's tail along each axis the arrow " <>
            "runs, as a share of the panel's width and height."
      ]
    ]
  end

  @impl Giggly.Geom
  def new(options) do
    arrow = %{
      curvature: Keyword.fetch!(options, :curvature),
      head: Keyword.fetch!(options, :arrow_head),
      length: head_length(Keyword.fetch!(options, :arrow_length)),
      half_angle: Keyword.fetch!(options, :arrow_angle) * :math.pi() / 180,
      ends: Keyword.fetch!(options, :ends),
      label_gap: Keyword.fetch!(options, :label_gap)
    }

    %__MODULE__{sketch: SketchGeom.sketch(options), arrow: arrow}
  end

  defp head_length(:auto), do: :auto
  defp head_length(millimetres), do: millimetres * @points_per_millimetre

  @impl Giggly.Geom
  def accepted_aesthetics(_geom),
    do:
      [:x, :y, :xend, :yend, :label, :alpha, :color, :family, :group, :linetype] ++
        [:linewidth, :size]

  @impl Giggly.Geom
  def required_aesthetics(_geom), do: [:x, :y, :xend, :yend]

  @impl Giggly.Geom
  def numeric_aesthetics(_geom), do: []

  @impl Giggly.Geom
  def written_aesthetics(_geom), do: []

  # ggsketch's: black, 0.5 mm wide, solid, labels 3.88 mm high in the default family.
  @impl Giggly.Geom
  def default_aesthetics(_geom, _element),
    do: [
      color: "#000000",
      linewidth: 0.5,
      linetype: {},
      alpha: nil,
      size: 3.88,
      family: "",
      label: nil
    ]

  @impl Giggly.Geom
  def setup_data(_geom, frame, _axis_types), do: frame

  # Each row's tail and tip placed in the panel, with its looks, and its label laid out by
  # Giggly's text, handed to the drawing; a row missing its tail or tip draws nothing.
  @impl Giggly.Geom
  def draw_panel(geom, frame, context) do
    tails = placed(context, DataFrame.pull(frame, :x), DataFrame.pull(frame, :y))
    tips = placed(context, DataFrame.pull(frame, :xend), DataFrame.pull(frame, :yend))
    colors = Enum.map(DataFrame.pull(frame, :color), fn color -> Mark.hex(color || :none) end)

    opacities =
      Enum.zip_with(DataFrame.pull(frame, :color), DataFrame.pull(frame, :alpha), fn color,
                                                                                     alpha ->
        Mark.opacity(color || :none, alpha)
      end)

    widths =
      Enum.map(DataFrame.pull(frame, :linewidth), fn width ->
        if is_number(width), do: width * @line_points_per_millimetre, else: 0.0
      end)

    labels = labels(frame, tails, tips, context)

    arrows =
      [tails, tips, colors, opacities, widths, labels]
      |> Enum.zip_with(fn [tail, tip, color, opacity, width, label] ->
        %{tail: tail, tip: tip, color: color, opacity: opacity, width: width, label: label}
      end)
      |> Enum.reject(fn arrow -> arrow.tail == :none or arrow.tip == :none end)

    [%Arrows{arrows: arrows, arrow: geom.arrow, sketch: geom.sketch}]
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

  # Each row's label, as Giggly's text lays it out at the tail, justified away from the tip along
  # each axis, with which way it is set back, `{across, up}`, each -1, 0 or 1; `:none` for a row
  # with no label or an empty one. A row with no tail or tip draws no arrow, and so no label.
  defp labels(frame, tails, tips, context) do
    sides = Enum.zip_with(tails, tips, &sides/2)
    rows = DataFrame.row_count(frame)

    text_frame =
      DataFrame.new(
        x: DataFrame.pull(frame, :x),
        y: DataFrame.pull(frame, :y),
        label: DataFrame.pull(frame, :label),
        angle: List.duplicate(0.0, rows),
        color: DataFrame.pull(frame, :color),
        alpha: DataFrame.pull(frame, :alpha),
        size: DataFrame.pull(frame, :size),
        family: DataFrame.pull(frame, :family),
        hjust: Enum.map(sides, fn sides -> 0.5 + 0.5 * across(sides) end),
        vjust: Enum.map(sides, fn sides -> 0.5 + 0.5 * up(sides) end),
        fontface: List.duplicate(:plain, rows),
        lineheight: List.duplicate(1.2, rows)
      )

    boxes = Geom.Text.label_boxes(Geom.new(Geom.Text, []), text_frame, context)

    Enum.zip_with(boxes, sides, fn
      :none, _sides -> :none
      box, sides -> %{primitives: box.primitives, sides: sides}
    end)
  end

  # A row with no tail or tip, whose label is never drawn, is laid out centred.
  defp across({across, _up}), do: across
  defp across(:none), do: 0

  defp up({_across, up}), do: up
  defp up(:none), do: 0

  # Which way along each axis the arrow runs from its tail: the sign of each difference.
  defp sides({x, y}, {end_x, end_y}), do: {sign(end_x - x), sign(end_y - y)}
  defp sides(_tail, _tip), do: :none

  defp sign(difference) when difference > 0, do: 1
  defp sign(difference) when difference < 0, do: -1
  defp sign(_level), do: 0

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

  # A key's size or width in millimetres, a missing one 0.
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

  @doc false
  @spec validate_curvature(term()) :: {:ok, number() | :auto} | {:error, String.t()}
  def validate_curvature(:auto), do: {:ok, :auto}
  def validate_curvature(value) when is_number(value), do: {:ok, value}

  def validate_curvature(value),
    do: {:error, "expected a number or :auto, got: #{inspect(value)}"}
end

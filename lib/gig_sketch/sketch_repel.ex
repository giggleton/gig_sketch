defmodule GigSketch.SketchRepel do
  @moduledoc false

  # The repelled labels' one implementation. `GigSketch.SketchTextRepel` and
  # `GigSketch.SketchLabelRepel` each say `use GigSketch.SketchRepel` with the gig_repel geom they
  # draw through (`delegate:`), its defaults here (`defaults:`), the looks theirs default to
  # (`looks:`) and whether their labels have boxes to round (`rounded:`). Both are defined only
  # where gig_repel is, an optional dependency; this module names nothing of it, so it compiles
  # without.
  #
  # gig_repel's geom takes the rows, lays the labels out and draws them and their leaders, and what
  # it draws is drawn by hand (`GigSketch.HandMoved`). Its layout is ggrepel's, not ggsketch's,
  # which leaves labels over points and leaders behind other labels; the room round each label, the
  # shortest leader and the looks default to ggsketch 2.0.0's, its inches written in gig_repel's
  # lines of 14.4 points: 0.05 inches is 0.25 lines.
  #
  # Its options are gig_repel's geom's, but for `label_r:`, whose place `corner_radius:` takes, as
  # ggsketch's, and the hand's. One `seed:` seeds the layout and the strokes, as ggsketch's does.
  # Its legend key is ggsketch's, a wavy line (`GigSketch.KeyWave`), as wide and dashed as the
  # label's border where it has one and as its leaders where it has none.

  alias Giggly.DataFrame
  alias Giggly.Geom
  alias Giggly.Geom.Mark
  alias GigSketch.{HandMoved, KeyWave, Sketch, SketchGeom}

  # A line width in millimetres as Giggly writes it in points, and a length in millimetres in
  # points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72
  @points_per_millimetre 72 / 25.4

  # How the leaders are drawn: their width in millimetres and their line type.
  @type leader :: %{linewidth: number(), linetype: term()}

  @type t :: %{
          required(:delegate) => Geom.t(),
          required(:sketch) => Sketch.t(),
          required(:corner_radius) => number(),
          required(:leader) => leader(),
          optional(atom()) => term()
        }

  @doc false
  defmacro __using__(options) do
    delegate = Keyword.fetch!(options, :delegate)
    defaults = Keyword.fetch!(options, :defaults)
    looks = Keyword.fetch!(options, :looks)
    rounded = Keyword.fetch!(options, :rounded)

    quote do
      use Giggly.Geom

      @enforce_keys [:delegate, :sketch, :corner_radius, :leader]
      defstruct @enforce_keys

      @opaque t :: %__MODULE__{
                delegate: Giggly.Geom.t(),
                sketch: GigSketch.Sketch.t(),
                corner_radius: number(),
                leader: GigSketch.SketchRepel.leader()
              }

      @impl Giggly.Geom
      def options,
        do: GigSketch.SketchRepel.options(unquote(delegate), unquote(defaults), unquote(rounded))

      @impl Giggly.Geom
      def new(options),
        do: struct!(__MODULE__, GigSketch.SketchRepel.fields(unquote(delegate), options))

      @impl Giggly.Geom
      def accepted_aesthetics(geom), do: unquote(delegate).accepted_aesthetics(geom.delegate)

      @impl Giggly.Geom
      def required_aesthetics(geom), do: unquote(delegate).required_aesthetics(geom.delegate)

      @impl Giggly.Geom
      def numeric_aesthetics(geom), do: unquote(delegate).numeric_aesthetics(geom.delegate)

      @impl Giggly.Geom
      def default_aesthetics(geom, element),
        do:
          GigSketch.SketchGeom.default_aesthetics(
            geom.delegate,
            element,
            :stroked,
            unquote(looks)
          )

      @impl Giggly.Geom
      def setup_data(geom, frame, axis_types),
        do: Giggly.Geom.setup_data(geom.delegate, frame, axis_types)

      @impl Giggly.Geom
      def draw_panel(geom, frame, context),
        do: GigSketch.SketchRepel.draw_panel(geom, frame, context)

      @impl Giggly.Geom
      def draw_key(geom, key, _context), do: GigSketch.SketchRepel.draw_key(geom, key)

      @impl Giggly.Geom
      def key_size(geom, key, _context), do: GigSketch.SketchRepel.key_size(geom, key)
    end
  end

  # The delegate's options with ggsketch's defaults, then the hand's, whose `seed:` is the
  # layout's too, and `corner_radius:` for labels with boxes.
  @doc false
  @spec options(module(), keyword(), boolean()) :: keyword()
  def options(delegate, defaults, rounded) do
    moved =
      delegate.options()
      |> Keyword.drop([:label_r, :seed])
      |> Enum.map(fn {name, schema} ->
        case Keyword.fetch(defaults, name) do
          {:ok, default} -> {name, Keyword.put(schema, :default, default)}
          :error -> {name, schema}
        end
      end)

    hand =
      :stroked
      |> SketchGeom.hand_options([roughness: 1, bowing: 0.6], false)
      |> Keyword.update!(:seed, fn schema ->
        doc =
          "The seed the labels are laid out and the strokes drawn from: the same seed draws " <>
            "the same plot."

        Keyword.put(schema, :doc, doc)
      end)

    moved ++ corners(rounded) ++ hand
  end

  defp corners(false), do: []

  defp corners(true) do
    [
      corner_radius: [
        type: {:custom, SketchGeom, :validate_share, []},
        default: 0.3,
        doc:
          "How round each box's corners are, from 0, square, to 1: each corner a quarter of " <>
            "an ellipse that share of half the box's width across and of half its height up."
      ]
    ]
  end

  # A geom's fields from its validated options: the delegate, its boxes' corners left square for
  # the hand to round, built by its own `new/1` since its options are already checked.
  @doc false
  @spec fields(module(), keyword()) :: keyword()
  def fields(delegate, options) do
    {corner_radius, options} = Keyword.pop(options, :corner_radius, 0)

    moved =
      options
      |> Keyword.take(Keyword.keys(delegate.options()))
      |> Keyword.put(:label_r, {0.0, :points})

    [
      delegate: delegate.new(moved),
      sketch: %{SketchGeom.sketch(options) | fill_style: :solid},
      corner_radius: corner_radius,
      leader: %{
        linewidth: Keyword.fetch!(options, :segment_linewidth),
        linetype: Keyword.get(options, :segment_linetype, {})
      }
    ]
  end

  @doc false
  @spec draw_panel(t(), DataFrame.t(), Geom.Context.t()) :: [HandMoved.t()]
  def draw_panel(geom, frame, context) do
    geom.delegate
    |> Geom.draw_panel(faded(frame), context)
    |> Enum.map(fn drawing ->
      %HandMoved{drawing: drawing, sketch: geom.sketch, corner_radius: geom.corner_radius}
    end)
  end

  # Each row's colour with its alpha written into it, since Giggly's label, as ggplot2's, fades its
  # box's fill alone, where ggsketch's fades its outline and its text too.
  defp faded(frame) do
    colors =
      Enum.zip_with(DataFrame.pull(frame, :color), DataFrame.pull(frame, :alpha), fn
        color, _alpha when color in [nil, :none] ->
          color

        color, alpha ->
          byte = round(Mark.opacity(color, alpha) * 255)
          Mark.hex(color) <> Base.encode16(<<byte>>)
      end)

    DataFrame.put(frame, :color, colors)
  end

  @doc false
  @spec draw_key(t(), map()) :: [KeyWave.t()]
  def draw_key(geom, key) do
    look = Map.merge(geom.leader, key)
    color = look.color || :none
    width = millimetres(look.linewidth)

    [
      %KeyWave{
        color: Mark.hex(color),
        opacity: Mark.opacity(color, look.alpha),
        stroke_width: width * @line_points_per_millimetre,
        dashes: Mark.line_dashes(look.linetype, width),
        sketch: geom.sketch
      }
    ]
  end

  # As ggplot2 sizes a key whose drawing names no size: its label's size and its line's width
  # together, each in millimetres, a missing one 0.
  @doc false
  @spec key_size(t(), map()) :: {float(), float()}
  def key_size(geom, key) do
    look = Map.merge(geom.leader, key)
    side = (millimetres(look.size) + millimetres(look.linewidth)) * @points_per_millimetre
    {side, side}
  end

  defp millimetres(value) when is_number(value), do: value
  defp millimetres(_missing), do: 0.0
end

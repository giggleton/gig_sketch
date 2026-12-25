defmodule GigSketch.SketchGeom do
  @moduledoc false

  # The sketched geoms' one implementation. Each sketched geom's module (`GigSketch.SketchBar` and
  # the rest) says `use GigSketch.SketchGeom` with the Giggly geom it draws through (`delegate:`),
  # what it draws (`kind:`, `t:kind/0`) and its default roughness, and is the struct a layer
  # records: the delegate, built with `Giggly.Geom.new/2` from the delegate's own options among the
  # call's, and the sketch (`GigSketch.Sketch`) its sketch options set. Every callback is the
  # delegate's but its options, its defaults, its drawing and its legend keys: what the delegate
  # draws, in a panel or a key, is handed to the sketch in a `Giggly.Drawing.Styled`, so it is
  # drawn by hand at the size of its cell.
  #
  # Its options are the delegate's, then `roughness:`, `bowing:`, `n_passes:` and `seed:`, as
  # ggsketch names them, a point's but `bowing:`, since its loops do not bow; and a filled geom's
  # `fill_style:`, `hachure_angle:`, `hachure_gap:` and `fill_weight:`, so Giggly's layer call
  # refuses a fill option on a line or a point, naming the function. Where the geom says it is
  # `rounded:` (bars, rectangles, tiles) it takes `corner_radius:`, and where it says it takes
  # `media:` (lines, paths, steps, segments and the rest that ggsketch takes a medium for),
  # `medium:`. Where it says it maps `roughness` (`maps: [:roughness]`), each mark is drawn as rough
  # as its row says (`GigSketch.Roughness`), and where it takes a medium, each line in the medium
  # its rows say (`GigSketch.MappedMedium`), and where it maps `pressure`, each line as wide along it
  # as its rows say (`GigSketch.Pressure`): each run of marks alike in them is handed to the
  # delegate and drawn apart, in the order the delegate draws them, and each legend key as its own
  # values say. A look set for the layer is every mark's: `GigSketch`'s layer functions unmap it, and
  # each row's is then the layer's own (`default_looks/2`).
  # A legend key is drawn with square corners, as ggsketch's are. `hachure_gap` is
  # millimetres, as every length a layer takes is, `:auto` the sketch's own rule. Its looks default
  # to ggsketch's: a filled geom's black outline 0.5 mm wide round a grey65 fill, a line's or a
  # point's black, the delegate's for everything else; each colour the theme's ink, black by
  # default, or a mix of it with the theme's paper, white by default, so that they show on a dark
  # ground, where ggsketch's stay black.

  alias Giggly.DataFrame
  alias Giggly.Drawing.Styled
  alias Giggly.Geom
  alias Giggly.Geom.Context
  alias GigSketch.{MappedMedium, Medium, Pressure, Roughness, Sketch}
  alias Scales.ColorOperations

  # What a sketched geom draws: filled marks, with an outline and a fill; stroked ones, lines and
  # paths; or points, loops round each.
  @type kind :: :filled | :stroked | :point

  # The hand's looks a geom's marks may each take from its row.
  @type look :: :roughness | :pressure | :medium

  # A line width in millimetres as Giggly writes it in points, and a length in millimetres in
  # points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72
  @points_per_millimetre 72 / 25.4
  # The options that set the sketch rather than its delegate.
  @sketch_options [
    :roughness,
    :bowing,
    :n_passes,
    :medium,
    :seed,
    :fill_style,
    :hachure_angle,
    :hachure_gap,
    :fill_weight,
    :corner_radius
  ]

  @doc false
  defmacro __using__(options) do
    delegate = Keyword.fetch!(options, :delegate)
    kind = Keyword.fetch!(options, :kind)
    defaults = Keyword.take(options, [:roughness, :bowing, :fill_style])
    looks = Keyword.get(options, :looks, :sketch)
    # Giggly's own geoms state their marks' widths beside their functions, out of a plugin's
    # reach, so a sketched geom whose delegate's marks have one (a bar's, a violin's) says so.
    own_width = Keyword.get(options, :own_width, false)
    rounded = Keyword.get(options, :rounded, false)
    media = Keyword.get(options, :media, false)
    looks_mapped = Keyword.get(options, :maps, []) ++ if(media, do: [:medium], else: [])

    quote do
      use Giggly.Geom

      @enforce_keys [:delegate, :sketch]
      defstruct @enforce_keys

      @opaque t :: %__MODULE__{
                delegate: Giggly.Geom.t(),
                sketch: GigSketch.Sketch.t()
              }

      @impl Giggly.Geom
      def options,
        do:
          GigSketch.SketchGeom.options(
            unquote(delegate),
            unquote(kind),
            unquote(defaults),
            unquote(rounded)
          ) ++ GigSketch.SketchGeom.medium_options(unquote(media))

      @impl Giggly.Geom
      def new(options) do
        %__MODULE__{
          delegate: GigSketch.SketchGeom.delegate(unquote(delegate), options),
          sketch: GigSketch.SketchGeom.sketch(options, unquote(media))
        }
      end

      # The hand's looks its rows may map, which its layer function unmaps where a call sets one.
      @doc false
      @spec mapped_looks() :: [GigSketch.SketchGeom.look()]
      def mapped_looks, do: unquote(looks_mapped)

      @impl Giggly.Geom
      def option_conflicts(options),
        do:
          unquote(delegate).option_conflicts(
            Keyword.take(options, Keyword.keys(unquote(delegate).options()))
          )

      @impl Giggly.Geom
      def accepted_aesthetics(geom),
        do: unquote(delegate).accepted_aesthetics(geom.delegate) ++ mapped_looks()

      @impl Giggly.Geom
      def default_scales(_geom), do: GigSketch.SketchGeom.default_scales(mapped_looks())

      @impl Giggly.Geom
      def required_aesthetics(geom), do: unquote(delegate).required_aesthetics(geom.delegate)

      @impl Giggly.Geom
      def numeric_aesthetics(geom), do: unquote(delegate).numeric_aesthetics(geom.delegate)

      @impl Giggly.Geom
      def written_aesthetics(geom), do: unquote(delegate).written_aesthetics(geom.delegate)

      @impl Giggly.Geom
      def default_aesthetics(geom, element),
        do:
          GigSketch.SketchGeom.default_aesthetics(
            geom.delegate,
            element,
            unquote(kind),
            unquote(looks)
          ) ++ GigSketch.SketchGeom.default_looks(geom, mapped_looks())

      @impl Giggly.Geom
      def row_defaults(geom, frame, element),
        do:
          GigSketch.SketchGeom.row_defaults(
            geom.delegate,
            frame,
            element,
            unquote(kind),
            unquote(looks)
          ) ++ GigSketch.SketchGeom.row_looks(geom, frame, mapped_looks())

      @impl Giggly.Geom
      def setup_params(geom, frame),
        do: %{geom | delegate: Giggly.Geom.setup_params(geom.delegate, frame)}

      @impl Giggly.Geom
      def setup_data(geom, frame, axis_types),
        do: Giggly.Geom.setup_data(geom.delegate, frame, axis_types)

      @impl Giggly.Geom
      def draw_panel(geom, frame, context),
        do: GigSketch.SketchGeom.draw_panel(geom, frame, context, mapped_looks())

      @impl Giggly.Geom
      def draw_key(geom, key, context),
        do:
          GigSketch.SketchGeom.styled(
            Giggly.Geom.draw_key(geom.delegate, key, context),
            geom
            |> GigSketch.SketchGeom.keyed(key, mapped_looks())
            |> GigSketch.SketchGeom.squared()
          )

      @impl Giggly.Geom
      def key_size(geom, key, context), do: Giggly.Geom.key_size(geom.delegate, key, context)

      @impl Giggly.Geom
      def own_width?, do: unquote(own_width)
    end
  end

  # The options a sketched geom takes: its delegate's, then the hand's (`hand_options/3`).
  @doc false
  @spec options(module(), kind(), keyword(), boolean()) :: keyword()
  def options(delegate, kind, defaults, rounded),
    do: delegate.options() ++ hand_options(kind, defaults, rounded)

  # The options of the hand: the sketch's, its fill's where its marks are filled; a point's loops
  # do not bow, so it takes no `bowing:`, nor does an oval's (`GigSketch.SketchOval`), filled
  # loops. `defaults` gives the geom's own roughness, and its bowing and fill style where they are
  # not ggsketch's usual 1 and `:hachure`, as ggsketch's layers each take their own; `rounded`
  # adds `corner_radius:`.
  @doc false
  @spec hand_options(kind() | :oval, keyword(), boolean()) :: keyword()
  def hand_options(kind, defaults, rounded) do
    sketch = [
      roughness: [
        type: {:custom, __MODULE__, :validate_non_negative, []},
        default: Keyword.fetch!(defaults, :roughness),
        doc: "How rough each stroke is, 0 or more: 0 draws it straight."
      ],
      bowing: [
        type: {:custom, __MODULE__, :validate_non_negative, []},
        default: Keyword.get(defaults, :bowing, 1),
        doc: "How far each stroke bows out across its middle, times its roughness, 0 or more."
      ],
      n_passes: [
        type: :pos_integer,
        default: 2,
        doc: "How many strokes each line or outline is drawn with."
      ],
      seed: [
        type: :integer,
        default: 1,
        doc: "The seed the strokes are drawn from: the same seed draws the same plot."
      ]
    ]

    fill = [
      fill_style: [
        type:
          {:in,
           [
             :hachure,
             :cross_hatch,
             :dots,
             :dashed,
             :zigzag,
             :zigzag_line,
             :stipple,
             :pencil_shade,
             :scribble,
             :watercolor,
             :solid
           ]},
        default: Keyword.get(defaults, :fill_style, :hachure),
        doc:
          "How a mark is filled: `:hachure`, parallel lines; `:cross_hatch`, lines both ways; " <>
            "`:dashed`, the lines dashed; `:dots`, rows of dots; `:zigzag`, the lines joined " <>
            "end to start; `:zigzag_line`, one stroke there and back; `:stipple`, dots at " <>
            "random; `:pencil_shade`, loose pencil strokes; `:scribble`, one loose stroke there " <>
            "and back; `:watercolor`, washes and specks; `:solid`. A zigzag's or a scribble's " <>
            "joins stay inside the mark, and a watercolour inside it."
      ],
      hachure_angle: [
        type: {:custom, __MODULE__, :validate_number, []},
        default: 45,
        doc: "The hachure lines' angle in degrees, anticlockwise from level."
      ],
      hachure_gap: [
        type: {:custom, __MODULE__, :validate_gap, []},
        default: :auto,
        doc:
          "The gap between hachure lines in millimetres, above 0, or `:auto`, 15% of each " <>
            "mark's smaller side between about 1 and 10 mm."
      ],
      fill_weight: [
        type: {:custom, __MODULE__, :validate_non_negative, []},
        default: 0.5,
        doc: "The hachure lines' width in millimetres, 0 or more."
      ]
    ]

    corners = [
      corner_radius: [
        type: {:custom, __MODULE__, :validate_share, []},
        default: 0,
        doc:
          "How round each mark's corners are, from 0, square, to 1: each corner a quarter of " <>
            "an ellipse that share of half the mark's width across and of half its height up, " <>
            "so 1 draws the mark as an ellipse."
      ]
    ]

    case {kind, rounded} do
      {:filled, true} -> sketch ++ fill ++ corners
      {:filled, false} -> sketch ++ fill
      {:stroked, false} -> sketch
      {:point, false} -> Keyword.delete(sketch, :bowing)
      {:oval, false} -> Keyword.delete(sketch, :bowing) ++ fill
    end
  end

  # The option that says what a line is drawn with, where the geom takes one (`media:`).
  @doc false
  @spec medium_options(boolean()) :: keyword()
  def medium_options(false), do: []

  def medium_options(true) do
    [
      medium: [
        type: {:in, [:pen | Medium.names()]},
        default: :pen,
        doc:
          "What each line is drawn with: `:pen`, `n_passes:` thin strokes; `:ink`, " <>
            "`:fountain_pen` or `:ballpoint`, one stroke; `:brush`, wide in the middle and " <>
            "drawn out to nothing at its ends; `:pencil`, `:charcoal`, `:pastel`, `:chalk` or " <>
            "`:crayon`, faint uneven strokes over one another; `:marker` or `:highlighter`, " <>
            "wide, even and see-through; `:spray`, a cloud of dots. All but the pen draw each " <>
            "line `linewidth:` wide times a width of their own, and take no notice of " <>
            "`n_passes:` or of a line type's dashes."
      ]
    ]
  end

  # The delegate, built from its own options among a call's.
  @doc false
  @spec delegate(module(), keyword()) :: Geom.t()
  def delegate(module, options),
    do: Geom.new(module, Keyword.take(options, Keyword.keys(module.options())))

  # The sketch a call's validated options set, each length turned to points; a geom without fill
  # options leaves the fill at `GigSketch.Sketch`'s defaults, which its marks never draw.
  @doc false
  @spec sketch(keyword()) :: Sketch.t()
  def sketch(options), do: sketch(options, false)

  # The same, and, where the geom takes a medium, its layer's arrow, which a medium's heads are
  # made from (`GigSketch.Medium`).
  @doc false
  @spec sketch(keyword(), boolean()) :: Sketch.t()
  def sketch(options, true),
    do: %{sketch(options, false) | arrow: Keyword.get(options, :arrow, :none)}

  def sketch(options, false) do
    fields =
      options
      |> Keyword.take(@sketch_options)
      |> Enum.map(fn {option, value} -> field(option, value) end)

    struct!(Sketch, fields)
  end

  defp field(:n_passes, passes), do: {:passes, passes}
  defp field(:hachure_gap, :auto), do: {:hachure_gap, :auto}
  defp field(:hachure_gap, millimetres), do: {:hachure_gap, millimetres * @points_per_millimetre}

  defp field(:fill_weight, millimetres),
    do: {:fill_weight, millimetres * @line_points_per_millimetre}

  defp field(option, value), do: {option, value}

  # The delegate's defaults with ggsketch's over them: an outline in the ink 0.5 mm wide round a
  # fill mixed 0.651 of the way to the paper, R's grey65 by default, for a filled mark, the ink for
  # a line or a point, unless the geom gives its own looks, as ggsketch's layers each give theirs
  # (a violin's grey20 outline round a grey70 fill): `:ink`, `:paper` or `:accent`, the theme's, or
  # `{:mix, share}`, that share of the way from its ink to its paper.
  # `Giggly.Geom.default_aesthetics/2` puts the theme's colour and fill over these, where it gives
  # them.
  @doc false
  @spec default_aesthetics(Geom.t(), Geom.element(), kind(), :sketch | keyword()) :: keyword()
  def default_aesthetics(delegate, element, kind, looks) do
    sketched = sketched_looks(kind, looks, element)

    delegate
    |> Geom.default_aesthetics(element)
    |> Enum.map(fn {aesthetic, value} -> {aesthetic, Keyword.get(sketched, aesthetic, value)} end)
  end

  # The delegate's defaults for each row, where it gives them row by row as a map's features take
  # their own kind's (`Giggly.Geom.row_defaults/3`), with ggsketch's over every row of each.
  @doc false
  @spec row_defaults(Geom.t(), Giggly.DataFrame.t(), Geom.element(), kind(), :sketch | keyword()) ::
          [{atom(), list()}]
  def row_defaults(delegate, frame, element, kind, looks) do
    sketched = sketched_looks(kind, looks, element)

    delegate
    |> Geom.row_defaults(frame, element)
    |> Enum.map(fn {aesthetic, values} ->
      case Keyword.fetch(sketched, aesthetic) do
        {:ok, value} -> {aesthetic, List.duplicate(value, length(values))}
        :error -> {aesthetic, values}
      end
    end)
  end

  defp sketched_looks(:filled, :sketch, element),
    do: themed([color: :ink, fill: {:mix, 0.651}, linewidth: 0.5], element)

  defp sketched_looks(_kind, :sketch, element), do: themed([color: :ink], element)
  defp sketched_looks(_kind, looks, element), do: themed(looks, element)

  defp themed(looks, element),
    do: Enum.map(looks, fn {aesthetic, value} -> {aesthetic, themed_value(value, element)} end)

  defp themed_value(value, element) when value in [:ink, :paper, :accent],
    do: Map.fetch!(element, value)

  defp themed_value({:mix, share}, element),
    do: ColorOperations.mix(element.ink, element.paper, share)

  defp themed_value(value, _element), do: value

  # The scale each look a geom maps takes by default.
  @doc false
  @spec default_scales([look()]) :: map()
  def default_scales(looks) do
    Roughness.default_scales()
    |> Map.merge(Pressure.default_scales())
    |> Map.merge(MappedMedium.default_scales())
    |> Map.take(looks)
  end

  # The layer's own value of each look its geom maps, as the aesthetic's default, for all its rows
  # and keys, or for each of `frame`'s rows; a layer has no pressure of its own.
  @doc false
  @spec default_looks(%{sketch: Sketch.t()}, [look()]) :: keyword()
  def default_looks(geom, looks),
    do: Enum.map(looks, fn look -> {look, default_look(geom.sketch, look)} end)

  defp default_look(_sketch, :pressure), do: nil
  defp default_look(sketch, look), do: Map.fetch!(sketch, look)

  @doc false
  @spec row_looks(%{sketch: Sketch.t()}, DataFrame.t(), [look()]) :: [{atom(), list()}]
  def row_looks(geom, frame, looks) do
    rows = DataFrame.row_count(frame)

    geom
    |> default_looks(looks)
    |> Enum.map(fn {look, value} -> {look, List.duplicate(value, rows)} end)
  end

  # A panel's rows as the delegate draws them, handed to the sketch; where the geom maps a look,
  # each run of marks alike in it on its own. A run the delegate draws nothing for, its places
  # missing, may be missing its looks too.
  @doc false
  @spec draw_panel(struct(), DataFrame.t(), Context.t(), [look()]) :: [Styled.t()]
  def draw_panel(geom, frame, context, []) do
    geom.delegate
    |> Geom.draw_panel(frame, context)
    |> styled(geom)
  end

  def draw_panel(geom, frame, context, looks) do
    frame
    |> marks(looks, context)
    |> Enum.chunk_by(fn {values, _rows} -> values end)
    |> Enum.flat_map(fn [{values, _rows} | _rest] = run ->
      rows = Enum.flat_map(run, fn {_values, rows} -> rows end)

      case Geom.draw_panel(geom.delegate, DataFrame.slice(frame, rows), context) do
        [] -> []
        drawn -> styled(drawn, %{sketch: with_looks(geom.sketch, looks, values)})
      end
    end)
  end

  # Each of a panel's marks, its looks' values and its rows' places in the frame, in the order the
  # delegate draws them. A geom that maps `roughness` draws a mark a row; any other draws a line a
  # group, in the groups' order, in its first row's medium, as ggsketch does, and pressed along it
  # as its rows say.
  defp marks(frame, looks, context) do
    if :roughness in looks, do: row_marks(frame, looks), else: line_marks(frame, looks, context)
  end

  defp line_marks(frame, looks, context) do
    [:group | looks]
    |> Enum.map(fn column -> DataFrame.pull(frame, column) end)
    |> Enum.zip_with(fn [group | values] -> {group, values} end)
    |> Enum.with_index()
    |> Enum.group_by(fn {{group, _values}, _row} -> group end)
    |> Enum.sort_by(fn {group, _rows} -> group end)
    |> Enum.map(fn {group, line} ->
      rows = Enum.map(line, fn {_group_and_values, row} -> row end)

      values =
        line
        |> Enum.map(fn {{_group, values}, _row} -> values end)
        |> Enum.zip_with(fn values -> values end)
        |> Enum.zip_with(looks, fn
          pressures, :pressure -> Pressure.of_line(group, pressures, {frame, rows}, context)
          [first | _rest], _look -> first
        end)

      {values, rows}
    end)
  end

  defp row_marks(frame, looks) do
    looks
    |> Enum.map(fn look -> DataFrame.pull(frame, look) end)
    |> Enum.zip_with(fn values -> values end)
    |> Enum.with_index(fn values, row -> {values, [row]} end)
  end

  # The geom with the looks a legend's key says.
  @doc false
  @spec keyed(struct(), map(), [look()]) :: struct()
  def keyed(geom, key, looks) do
    values = Enum.map(looks, fn look -> Map.fetch!(key, look) end)
    %{geom | sketch: with_looks(geom.sketch, looks, values)}
  end

  defp with_looks(sketch, looks, values) do
    looks
    |> Enum.zip(values)
    |> Enum.reduce(sketch, fn
      {:roughness, roughness}, sketch -> Roughness.roughen(sketch, roughness)
      {:pressure, pressure}, sketch -> Pressure.pressed(sketch, pressure)
      {:medium, medium}, sketch -> MappedMedium.drawn_in(sketch, medium)
    end)
  end

  # What the delegate drew, handed to the geom's sketch to be drawn by hand; none draws nothing.
  @doc false
  @spec styled([Geom.primitive()], %{sketch: Sketch.t()}) :: [Styled.t()]
  def styled(primitives, geom), do: [%Styled{primitives: primitives, style: geom.sketch}]

  # The geom with its sketch's corners square, as its legend keys are drawn.
  @doc false
  @spec squared(%{sketch: Sketch.t()}) :: %{sketch: Sketch.t()}
  def squared(geom), do: %{geom | sketch: %{geom.sketch | corner_radius: 0}}

  # `Giggly.Plot.continuous_scale/3`'s options for a scale of a look from `range:`'s first value to
  # its second, which `schema` checks, from those a call of `function` gives: the range its palette,
  # no legend unless asked for, as ggsketch's, and the rest as they are. `meaning` says what the
  # range gives, for a call that gives `palette:` in its place.
  @doc false
  @spec range_scale(keyword(), String.t(), keyword(), String.t()) :: keyword()
  def range_scale(options, function, schema, meaning) do
    if Keyword.has_key?(options, :palette),
      do: raise(ArgumentError, "#{function} takes range:, #{meaning}, not palette:")

    {own, others} = Keyword.split(options, [:range])
    [range: range] = NimbleOptions.validate!(own, schema)

    [function: function, palette: {:rescale, range}] ++ Keyword.put_new(others, :guide, :none)
  end

  @doc false
  @spec validate_range(term()) :: {:ok, {number(), number()}} | {:error, String.t()}
  def validate_range({low, high} = range)
      when is_number(low) and low >= 0 and is_number(high) and high >= 0,
      do: {:ok, range}

  def validate_range(range),
    do: {:error, "expected {low, high}, two numbers, 0 or more, got: #{inspect(range)}"}

  @doc false
  @spec validate_non_negative(term()) :: {:ok, number()} | {:error, String.t()}
  def validate_non_negative(value) when is_number(value) and value >= 0, do: {:ok, value}

  def validate_non_negative(value),
    do: {:error, "expected a number, 0 or more, got: #{inspect(value)}"}

  @doc false
  @spec validate_share(term()) :: {:ok, number()} | {:error, String.t()}
  def validate_share(value) when is_number(value) and value >= 0 and value <= 1, do: {:ok, value}
  def validate_share(value), do: {:error, "expected a number from 0 to 1, got: #{inspect(value)}"}

  @doc false
  @spec validate_number(term()) :: {:ok, number()} | {:error, String.t()}
  def validate_number(value) when is_number(value), do: {:ok, value}
  def validate_number(value), do: {:error, "expected a number, got: #{inspect(value)}"}

  @doc false
  @spec validate_gap(term()) :: {:ok, number() | :auto} | {:error, String.t()}
  def validate_gap(:auto), do: {:ok, :auto}
  def validate_gap(value) when is_number(value) and value > 0, do: {:ok, value}

  def validate_gap(value),
    do: {:error, "expected a gap in millimetres above 0, or :auto, got: #{inspect(value)}"}
end

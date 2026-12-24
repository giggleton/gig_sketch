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
  # as its row says (`GigSketch.Roughness`), each run of rows alike in it handed to the delegate
  # and drawn apart, in the rows' order, and each legend key as rough as the key's value.
  # A legend key is drawn with square corners, as ggsketch's are. `hachure_gap` is
  # millimetres, as every length a layer takes is, `:auto` the sketch's own rule. Its looks default
  # to ggsketch's: a filled geom's black outline 0.5 mm wide round a grey65 fill, a line's or a
  # point's black, the delegate's for everything else.

  alias Giggly.DataFrame
  alias Giggly.Drawing.Styled
  alias Giggly.Geom
  alias Giggly.Geom.Context
  alias GigSketch.{Medium, Roughness, Sketch}

  # What a sketched geom draws: filled marks, with an outline and a fill; stroked ones, lines and
  # paths; or points, loops round each.
  @type kind :: :filled | :stroked | :point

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
    maps = Keyword.get(options, :maps, [])

    quote do
      use Giggly.Geom

      @enforce_keys [:delegate, :sketch, :by_row]
      defstruct @enforce_keys

      @opaque t :: %__MODULE__{
                delegate: Giggly.Geom.t(),
                sketch: GigSketch.Sketch.t(),
                by_row: boolean()
              }

      @impl Giggly.Geom
      def options,
        do:
          GigSketch.SketchGeom.options(
            unquote(delegate),
            unquote(kind),
            unquote(defaults),
            unquote(rounded),
            unquote(maps)
          ) ++ GigSketch.SketchGeom.medium_options(unquote(media))

      @impl Giggly.Geom
      def new(options) do
        %__MODULE__{
          delegate: GigSketch.SketchGeom.delegate(unquote(delegate), options),
          sketch:
            options
            |> Keyword.put_new(:roughness, unquote(Keyword.fetch!(defaults, :roughness)))
            |> GigSketch.SketchGeom.sketch(unquote(media)),
          by_row: unquote(maps) != [] and GigSketch.Roughness.by_row?(options)
        }
      end

      @impl Giggly.Geom
      def option_conflicts(options),
        do:
          unquote(delegate).option_conflicts(
            Keyword.take(options, Keyword.keys(unquote(delegate).options()))
          )

      @impl Giggly.Geom
      def accepted_aesthetics(geom),
        do: unquote(delegate).accepted_aesthetics(geom.delegate) ++ unquote(maps)

      @impl Giggly.Geom
      def default_scales(_geom), do: GigSketch.SketchGeom.default_scales(unquote(maps))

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
          ) ++ GigSketch.SketchGeom.default_roughness(geom, unquote(maps))

      @impl Giggly.Geom
      def row_defaults(geom, frame, element),
        do:
          GigSketch.SketchGeom.row_defaults(
            geom.delegate,
            frame,
            element,
            unquote(kind),
            unquote(looks)
          ) ++ GigSketch.SketchGeom.row_roughness(geom, frame, unquote(maps))

      @impl Giggly.Geom
      def setup_params(geom, frame),
        do: %{geom | delegate: Giggly.Geom.setup_params(geom.delegate, frame)}

      @impl Giggly.Geom
      def setup_data(geom, frame, axis_types),
        do: Giggly.Geom.setup_data(geom.delegate, frame, axis_types)

      @impl Giggly.Geom
      def draw_panel(geom, frame, context),
        do: GigSketch.SketchGeom.draw_panel(geom, frame, context)

      @impl Giggly.Geom
      def draw_key(geom, key, context),
        do:
          GigSketch.SketchGeom.styled(
            Giggly.Geom.draw_key(geom.delegate, key, context),
            geom |> GigSketch.SketchGeom.keyed(key) |> GigSketch.SketchGeom.squared()
          )

      @impl Giggly.Geom
      def key_size(geom, key, context), do: Giggly.Geom.key_size(geom.delegate, key, context)

      @impl Giggly.Geom
      def own_width?, do: unquote(own_width)
    end
  end

  # The options a sketched geom takes: its delegate's, then the hand's (`hand_options/4`).
  @doc false
  @spec options(module(), kind(), keyword(), boolean(), [:roughness]) :: keyword()
  def options(delegate, kind, defaults, rounded, maps),
    do: delegate.options() ++ hand_options(kind, defaults, rounded, maps)

  # The options of the hand: the sketch's, its fill's where its marks are filled; a point's loops
  # do not bow, so it takes no `bowing:`, nor does an oval's (`GigSketch.SketchOval`), filled
  # loops. `defaults` gives the geom's own roughness, and its bowing and fill style where they are
  # not ggsketch's usual 1 and `:hachure`, as ggsketch's layers each take their own; `rounded`
  # adds `corner_radius:`. A roughness the rows may map (`maps`) is given no default here, so a
  # layer's own is told from none given; `new/1` puts the geom's in.
  @doc false
  @spec hand_options(kind() | :oval, keyword(), boolean()) :: keyword()
  def hand_options(kind, defaults, rounded), do: hand_options(kind, defaults, rounded, [])

  @doc false
  @spec hand_options(kind() | :oval, keyword(), boolean(), [:roughness]) :: keyword()
  def hand_options(kind, defaults, rounded, maps) do
    sketch = [
      roughness: roughness_option(Keyword.fetch!(defaults, :roughness), maps),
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

  defp roughness_option(default, []) do
    [
      type: {:custom, __MODULE__, :validate_non_negative, []},
      default: default,
      doc: "How rough each stroke is, 0 or more: 0 draws it straight."
    ]
  end

  defp roughness_option(default, [:roughness]) do
    [
      type: {:custom, __MODULE__, :validate_non_negative, []},
      doc:
        "How rough each stroke of every mark is, 0 or more, whatever is mapped: 0 draws it " <>
          "straight. When not given, each mark's is its mapped `roughness`, or #{default}."
    ]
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

  # The delegate's defaults with ggsketch's over them: a black outline 0.5 mm wide round a grey65
  # fill for a filled mark, black for a line or a point, unless the geom gives its own looks, as
  # ggsketch's layers each give theirs (a violin's grey20 outline round a grey70 fill).
  # `Giggly.Geom.default_aesthetics/2` puts the theme's colour and fill over these, where it gives
  # them.
  @doc false
  @spec default_aesthetics(Geom.t(), Geom.element(), kind(), :sketch | keyword()) :: keyword()
  def default_aesthetics(delegate, element, kind, looks) do
    sketched = sketched_looks(kind, looks)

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
    sketched = sketched_looks(kind, looks)

    delegate
    |> Geom.row_defaults(frame, element)
    |> Enum.map(fn {aesthetic, values} ->
      case Keyword.fetch(sketched, aesthetic) do
        {:ok, value} -> {aesthetic, List.duplicate(value, length(values))}
        :error -> {aesthetic, values}
      end
    end)
  end

  defp sketched_looks(:filled, :sketch), do: [color: "#000000", fill: "#A6A6A6", linewidth: 0.5]
  defp sketched_looks(_kind, :sketch), do: [color: "#000000"]
  defp sketched_looks(_kind, looks), do: looks

  # The scale a mapped roughness takes, where the geom maps one.
  @doc false
  @spec default_scales([:roughness]) :: map()
  def default_scales([]), do: %{}
  def default_scales([:roughness]), do: Roughness.default_scales()

  # The layer's own roughness as the default of an aesthetic, where the geom maps one, for all its
  # rows and keys, or for each of `frame`'s rows.
  @doc false
  @spec default_roughness(%{sketch: Sketch.t()}, [:roughness]) :: keyword()
  def default_roughness(_geom, []), do: []
  def default_roughness(geom, [:roughness]), do: [roughness: geom.sketch.roughness]

  @doc false
  @spec row_roughness(%{sketch: Sketch.t()}, DataFrame.t(), [:roughness]) :: [{atom(), list()}]
  def row_roughness(geom, frame, maps) do
    rows = DataFrame.row_count(frame)

    geom
    |> default_roughness(maps)
    |> Enum.map(fn {aesthetic, value} -> {aesthetic, List.duplicate(value, rows)} end)
  end

  # A panel's rows as the delegate draws them, handed to the sketch; where each mark is as rough as
  # its row says, each run of rows of one roughness on its own, so the marks keep their order. A
  # run the delegate draws nothing for, its places missing, may be missing its roughness too.
  @doc false
  @spec draw_panel(struct(), DataFrame.t(), Context.t()) :: [Styled.t()]
  def draw_panel(%{by_row: false} = geom, frame, context) do
    geom.delegate
    |> Geom.draw_panel(frame, context)
    |> styled(geom)
  end

  def draw_panel(geom, frame, context) do
    frame
    |> DataFrame.pull(:roughness)
    |> Enum.with_index()
    |> Enum.chunk_by(fn {roughness, _row} -> roughness end)
    |> Enum.flat_map(fn [{roughness, _row} | _rest] = run ->
      rows = Enum.map(run, fn {_roughness, row} -> row end)

      case Geom.draw_panel(geom.delegate, DataFrame.slice(frame, rows), context) do
        [] -> []
        drawn -> styled(drawn, %{sketch: Roughness.roughen(geom.sketch, roughness)})
      end
    end)
  end

  # The geom as rough as a legend's key says, where its marks are as rough as their rows say.
  @doc false
  @spec keyed(struct(), map()) :: struct()
  def keyed(%{by_row: false} = geom, _key), do: geom

  def keyed(geom, key),
    do: %{geom | sketch: Roughness.roughen(geom.sketch, Map.fetch!(key, :roughness))}

  # What the delegate drew, handed to the geom's sketch to be drawn by hand; none draws nothing.
  @doc false
  @spec styled([Geom.primitive()], %{sketch: Sketch.t()}) :: [Styled.t()]
  def styled(primitives, geom), do: [%Styled{primitives: primitives, style: geom.sketch}]

  # The geom with its sketch's corners square, as its legend keys are drawn.
  @doc false
  @spec squared(%{sketch: Sketch.t()}) :: %{sketch: Sketch.t()}
  def squared(geom), do: %{geom | sketch: %{geom.sketch | corner_radius: 0}}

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

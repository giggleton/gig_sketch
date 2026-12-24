defmodule GigSketch.SketchOval do
  @moduledoc false

  # The sketched circles' and ellipses' one implementation, a geom of gig_sketch's own, since
  # Giggly has none to draw through. `GigSketch.SketchCircle` says `use GigSketch.SketchOval,
  # radii: [:r]`, a circle `r` from its `x` and `y` along each axis, and `GigSketch.SketchEllipse`
  # `radii: [:a, :b]`, `a` along x and `b` along y, each in its axis's own units, as ggsketch
  # 2.0.0's `GeomSketchCircle` and `GeomSketchEllipse` take them, so a circle on axes of different
  # scales is drawn as an ellipse, as ggsketch draws it. Its setup writes each row's extent, `x`
  # less and more `a`, and `y` less and more `b`, a circle's `a` and `b` its `r`, so the axes cover
  # it. It places each row's middle and the ends of its two radii through the panel, as ggsketch
  # does, so each radius is the distance its end is placed from the middle, and hands them to a
  # drawing (`GigSketch.Ovals`) that works each out in points once the panel's size is
  # known, then hands the sketch an oval (`GigSketch.Oval`) for each with both radii above 0.
  #
  # Each oval is as rough as its row says (`GigSketch.Roughness`), each run of ovals of one
  # roughness a drawing of its own, in the rows' order, and so is each legend key.
  #
  # Its looks are ggsketch's: a black outline 0.5 mm wide and no fill, the alpha the outline's and
  # the fill's, the outline's width and line type the first row's, as ggsketch draws each layer's
  # outlines alike. It takes the hand's options but `bowing:`, which a loop does not read, and the
  # fill's (`GigSketch.SketchGeom.hand_options/4`); its fill's lines are drawn unbowed, as
  # ggsketch's are. Its legend key is a square drawn by hand, as ggsketch's is: the key Giggly's
  # rectangles draw (`Giggly.Geom.Rect`), its outline bowed as every sketched geom's is, its
  # corners square, since an oval takes no `corner_radius:`.

  alias Giggly.DataFrame
  alias Giggly.Drawing.Styled
  alias Giggly.Geom
  alias Giggly.Geom.{Context, Mark}
  alias GigSketch.{Ovals, Roughness, Sketch, SketchGeom}

  # A line width in millimetres as Giggly writes it in points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72

  @doc false
  defmacro __using__(options) do
    radii = Keyword.fetch!(options, :radii)

    quote do
      use Giggly.Geom

      @enforce_keys [:sketch, :by_row]
      defstruct @enforce_keys

      @opaque t :: %__MODULE__{sketch: GigSketch.Sketch.t(), by_row: boolean()}

      @impl Giggly.Geom
      def options, do: GigSketch.SketchOval.options()

      @impl Giggly.Geom
      def new(options) do
        %__MODULE__{
          sketch: GigSketch.SketchOval.sketch(options),
          by_row: GigSketch.Roughness.by_row?(options)
        }
      end

      @impl Giggly.Geom
      def accepted_aesthetics(_geom),
        do: [:x, :y | unquote(radii)] ++ GigSketch.SketchOval.looks()

      @impl Giggly.Geom
      def required_aesthetics(_geom), do: [:x, :y | unquote(radii)]

      @impl Giggly.Geom
      def numeric_aesthetics(_geom), do: GigSketch.SketchOval.numeric(unquote(radii))

      @impl Giggly.Geom
      def written_aesthetics(_geom), do: [:a, :b, :xmin, :xmax, :ymin, :ymax]

      @impl Giggly.Geom
      def default_aesthetics(geom, _element),
        do: GigSketch.SketchOval.default_aesthetics(geom)

      @impl Giggly.Geom
      def default_scales(_geom), do: GigSketch.Roughness.default_scales()

      @impl Giggly.Geom
      def setup_data(_geom, frame, _axis_types),
        do: GigSketch.SketchOval.setup_data(frame, unquote(radii))

      @impl Giggly.Geom
      def draw_panel(geom, frame, context),
        do: GigSketch.SketchOval.draw_panel(geom, frame, context)

      @impl Giggly.Geom
      def draw_key(geom, key, context),
        do: GigSketch.SketchOval.draw_key(geom, key, context)

      @impl Giggly.Geom
      def key_size(_geom, key, context), do: GigSketch.SketchOval.key_size(key, context)
    end
  end

  # The hand's options but `bowing:`, and the fill's.
  @doc false
  @spec options() :: keyword()
  def options, do: SketchGeom.hand_options(:oval, [roughness: 1], false, [:roughness])

  # The sketch the options set, as rough as `GigSketch.Sketch`'s 1 unless they say, unbowed, so
  # its fill's lines are drawn so; its loops never bow.
  @doc false
  @spec sketch(keyword()) :: Sketch.t()
  def sketch(options), do: %{SketchGeom.sketch(options) | bowing: 0}

  # The looks an oval is drawn in, beside its positions and radii.
  @doc false
  @spec looks() :: [atom()]
  def looks, do: [:alpha, :color, :fill, :group, :linetype, :linewidth, :roughness]

  @doc false
  @spec numeric([atom()]) :: [{atom(), String.t()}]
  def numeric([:r]), do: [r: "a circle is drawn as wide as its radius"]

  def numeric([:a, :b]),
    do: [
      a: "an ellipse is drawn as wide as its radius along x",
      b: "an ellipse is drawn as tall as its radius along y"
    ]

  # ggsketch's: a black outline 0.5 mm wide in a solid line, no fill, no alpha of its own; and the
  # layer's own roughness.
  @doc false
  @spec default_aesthetics(%{sketch: Sketch.t()}) :: keyword()
  def default_aesthetics(geom) do
    [
      color: "#000000",
      fill: nil,
      linewidth: 0.5,
      linetype: {},
      alpha: nil,
      roughness: geom.sketch.roughness
    ]
  end

  # Each row's radii, `a` along x and `b` along y, a circle's both its `r`, and its extent from
  # them, missing where its middle or a radius is missing.
  @doc false
  @spec setup_data(DataFrame.t(), [atom()]) :: DataFrame.t()
  def setup_data(frame, radii) do
    {across, up} = radii(frame, radii)
    xs = DataFrame.pull(frame, :x)
    ys = DataFrame.pull(frame, :y)

    frame
    |> DataFrame.put(:a, across)
    |> DataFrame.put(:b, up)
    |> DataFrame.put(:xmin, shifted(xs, across, -1))
    |> DataFrame.put(:xmax, shifted(xs, across, 1))
    |> DataFrame.put(:ymin, shifted(ys, up, -1))
    |> DataFrame.put(:ymax, shifted(ys, up, 1))
  end

  defp radii(frame, [:r]) do
    radius = DataFrame.pull(frame, :r)
    {radius, radius}
  end

  defp radii(frame, [:a, :b]), do: {DataFrame.pull(frame, :a), DataFrame.pull(frame, :b)}

  # Each place moved by its radius in the direction of `sign`, missing where either is missing.
  defp shifted(places, radii, sign) do
    Enum.zip_with(places, radii, fn place, radius ->
      if is_number(place) and is_number(radius), do: place + sign * radius
    end)
  end

  # Each row's middle and the ends of its radii placed in the panel, its looks, and the first
  # row's outline width and line type, handed to the drawing.
  @doc false
  @spec draw_panel(struct(), DataFrame.t(), Context.t()) :: [Geom.primitive()]
  def draw_panel(geom, frame, context) do
    xs = DataFrame.pull(frame, :x)
    ys = DataFrame.pull(frame, :y)
    across = DataFrame.pull(frame, :a)
    up = DataFrame.pull(frame, :b)
    middles = placed(context, xs, ys)
    ends_across = placed(context, shifted(xs, across, 1), ys)
    ends_up = placed(context, xs, shifted(ys, up, 1))
    alphas = DataFrame.pull(frame, :alpha)

    columns = [
      middles,
      ends_across,
      ends_up,
      looked(DataFrame.pull(frame, :color), alphas),
      looked(DataFrame.pull(frame, :fill), alphas),
      roughnesses(geom, frame)
    ]

    {width, line_type} = first_line(frame)

    columns
    |> Enum.zip_with(fn [middle, end_across, end_up, outline, fill, roughness] ->
      {roughness,
       %{middle: middle, radii: radii(middle, end_across, end_up), outline: outline, fill: fill}}
    end)
    |> Enum.filter(fn {_roughness, oval} -> oval.radii != :none end)
    |> Enum.chunk_by(fn {roughness, _oval} -> roughness end)
    |> Enum.map(fn [{roughness, _oval} | _rest] = run ->
      %Ovals{
        ovals: Enum.map(run, fn {_roughness, oval} -> oval end),
        stroke_width: width * @line_points_per_millimetre,
        dashes: Mark.line_dashes(line_type, width),
        sketch: Roughness.roughen(geom.sketch, roughness)
      }
    end)
  end

  # Each row's roughness: its own, or the layer's where the layer is given one.
  defp roughnesses(%{by_row: true}, frame), do: DataFrame.pull(frame, :roughness)

  defp roughnesses(geom, frame),
    do: List.duplicate(geom.sketch.roughness, DataFrame.row_count(frame))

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

  # A row's radii in the panel's units, each the distance its end is placed from the middle along
  # its own axis, as ggsketch measures them; `:none` where a place is missing.
  defp radii({x, y}, {end_x, _end_y}, {_other_x, end_y}), do: {abs(end_x - x), abs(end_y - y)}
  defp radii(_middle, _end_across, _end_up), do: :none

  # Each row's colour as its hex and its opacity at the row's alpha, `:none` where missing.
  defp looked(colors, alphas) do
    Enum.zip_with(colors, alphas, fn color, alpha ->
      color = color || :none
      {Mark.hex(color), Mark.opacity(color, alpha)}
    end)
  end

  # The first row's outline width and line type, as ggsketch draws every outline in a layer, a
  # missing width or line type drawing none.
  defp first_line(frame) do
    case {DataFrame.pull(frame, :linewidth), DataFrame.pull(frame, :linetype)} do
      {[width | _widths], [line_type | _types]} when is_number(width) -> {width, line_type}
      _missing -> {0.0, :none}
    end
  end

  @doc false
  @spec draw_key(struct(), map(), Context.t()) :: [Styled.t()]
  def draw_key(geom, key, context) do
    drawn = Geom.draw_key(Geom.new(Giggly.Geom.Rect, []), key, context)
    %{sketch: sketch} = SketchGeom.keyed(geom, key)
    SketchGeom.styled(drawn, %{sketch: %{sketch | bowing: 1}})
  end

  @doc false
  @spec key_size(map(), Context.t()) :: {float(), float()}
  def key_size(key, context), do: Geom.key_size(Geom.new(Giggly.Geom.Rect, []), key, context)
end

defmodule GigSketch.SketchMark do
  @moduledoc false

  # The marks round groups of points, one implementation, a geom of gig_sketch's own, since Giggly
  # has none to draw through. `GigSketch.SketchMarkCircle` says `use GigSketch.SketchMark, shape:
  # :circle`, and the ellipse's, the rectangle's and the hull's modules theirs. A group's ring is
  # worked out in the axes' units (`GigSketch.BoundaryRing`), after the scales' transformations,
  # then placed in the panel and handed to a drawing (`GigSketch.Rings`), as ggsketch 2.0.0 does.
  #
  # Its setup writes the ring's extent in each of its rows, so the axes cover the mark; a hull
  # writes none, as ggsketch's does not, so its corners may pass the panel's edge. A group is taken
  # panel by panel: ggsketch writes one extent for a group's rows in every panel, though it draws
  # each panel's own, so under free scales its axes cover marks it does not draw. A row missing its
  # x or its y is left out, and a group with too few rows for a ring has no mark, where ggsketch's
  # setup stops with an error in all but its hull.
  #
  # Its looks are ggsketch's: a black outline 0.5 mm wide and no fill, each group's its first
  # row's, that row's alpha the outline's and the fill's. Its legend key is ggsketch's
  # (`GigSketch.KeySquare`).

  alias Giggly.DataFrame
  alias Giggly.Geom
  alias Giggly.Geom.{Context, Mark}
  alias GigSketch.{BoundaryRing, KeySquare, Rings, Sketch, SketchGeom}

  # A line width in millimetres as Giggly writes it in points, and a length in millimetres in
  # points.
  @line_points_per_millimetre 72.27 / 25.4 / 96 * 72
  @points_per_millimetre 72 / 25.4

  # The gap between a key's hachure lines, 0.22 inches in points.
  @key_gap 0.22 * 72

  @extents [:xmin, :xmax, :ymin, :ymax]

  @doc false
  defmacro __using__(options) do
    shape = Keyword.fetch!(options, :shape)

    quote do
      use Giggly.Geom

      @enforce_keys [:expand, :sketch]
      defstruct @enforce_keys

      @opaque t :: %__MODULE__{expand: number(), sketch: GigSketch.Sketch.t()}

      @impl Giggly.Geom
      def options, do: GigSketch.SketchMark.options()

      @impl Giggly.Geom
      def new(options) do
        %__MODULE__{
          expand: Keyword.fetch!(options, :expand),
          sketch: GigSketch.SketchGeom.sketch(options)
        }
      end

      @impl Giggly.Geom
      def accepted_aesthetics(_geom),
        do: [:alpha, :color, :fill, :group, :linetype, :linewidth, :x, :y]

      @impl Giggly.Geom
      def required_aesthetics(_geom), do: [:x, :y]

      @impl Giggly.Geom
      def written_aesthetics(_geom),
        do: GigSketch.SketchMark.written_aesthetics(unquote(shape))

      @impl Giggly.Geom
      def default_aesthetics(_geom, _element),
        do: [color: "#000000", fill: nil, linewidth: 0.5, linetype: {}, alpha: nil]

      @impl Giggly.Geom
      def setup_data(geom, frame, _axis_types),
        do: GigSketch.SketchMark.setup_data(unquote(shape), geom.expand, frame)

      @impl Giggly.Geom
      def draw_panel(geom, frame, context),
        do: GigSketch.SketchMark.draw_panel(unquote(shape), geom, frame, context)

      @impl Giggly.Geom
      def draw_key(geom, key, _context),
        do: GigSketch.SketchMark.draw_key(geom.sketch, key)

      @impl Giggly.Geom
      def key_size(_geom, key, _context), do: GigSketch.SketchMark.key_size(key)
    end
  end

  # How much larger than its points a mark is, then the hand's options and the fill's.
  @doc false
  @spec options() :: keyword()
  def options do
    [
      expand: [
        type: {:custom, SketchGeom, :validate_non_negative, []},
        default: 0.05,
        doc:
          "How much larger each mark is than the shape that just holds its points, as a share " <>
            "of its size, 0 or more."
      ]
    ] ++ SketchGeom.hand_options(:filled, [roughness: 1], false)
  end

  # The extent a mark's setup writes; a hull's writes none.
  @doc false
  @spec written_aesthetics(BoundaryRing.shape()) :: [atom()]
  def written_aesthetics(:hull), do: []
  def written_aesthetics(_shape), do: @extents

  # Each row with its group's ring's extent in its panel, missing where the group has no ring.
  @doc false
  @spec setup_data(BoundaryRing.shape(), number(), DataFrame.t()) :: DataFrame.t()
  def setup_data(:hull, _expand, frame), do: frame

  def setup_data(shape, expand, frame) do
    keys = Enum.zip(DataFrame.pull(frame, :panel), DataFrame.pull(frame, :group))
    points = Enum.zip(DataFrame.pull(frame, :x), DataFrame.pull(frame, :y))

    extents =
      keys
      |> Enum.zip(points)
      |> Enum.group_by(fn {key, _point} -> key end, fn {_key, point} -> point end)
      |> Map.new(fn {key, group_points} ->
        {key, extent(BoundaryRing.ring(shape, present(group_points), expand))}
      end)

    @extents
    |> Enum.with_index()
    |> Enum.reduce(frame, fn {name, index}, written ->
      column = Enum.map(keys, fn key -> extents |> Map.fetch!(key) |> elem(index) end)
      DataFrame.put(written, name, column)
    end)
  end

  defp extent([]), do: {nil, nil, nil, nil}

  defp extent(ring) do
    {{left, right}, {bottom, top}} = BoundaryRing.extent(ring)
    {left, right, bottom, top}
  end

  # The points with both an x and a y.
  defp present(points), do: Enum.filter(points, fn {x, y} -> is_number(x) and is_number(y) end)

  # Each group's ring placed in the panel, in the look of its first row with both an x and a y,
  # the groups in order.
  @doc false
  @spec draw_panel(
          BoundaryRing.shape(),
          %{expand: number(), sketch: Sketch.t()},
          DataFrame.t(),
          Context.t()
        ) ::
          [Geom.primitive()]
  def draw_panel(shape, geom, frame, context) do
    rings =
      frame
      |> rows()
      |> Enum.group_by(fn row -> row.group end)
      |> Enum.sort_by(fn {group, _rows} -> group end)
      |> Enum.flat_map(fn {_group, [first | _rest] = rows} ->
        points = Enum.map(rows, fn row -> row.point end)
        marked(BoundaryRing.ring(shape, points, geom.expand), first, context)
      end)

    [%Rings{rings: rings, sketch: geom.sketch}]
  end

  # The rows with both an x and a y, each its group, its point and its look.
  defp rows(frame) do
    names = [:x, :y, :group, :color, :fill, :alpha, :linewidth, :linetype]

    names
    |> Enum.map(fn name -> DataFrame.pull(frame, name) end)
    |> Enum.zip_with(fn [x, y, group, color, fill, alpha, line_width, line_type] ->
      %{
        point: {x, y},
        group: group,
        fill: looked(fill, alpha),
        outline: looked(color, alpha),
        line_width: line_width,
        line_type: line_type
      }
    end)
    |> Enum.filter(fn %{point: {x, y}} -> is_number(x) and is_number(y) end)
  end

  defp looked(color, alpha) do
    color = color || :none
    {Mark.hex(color), Mark.opacity(color, alpha)}
  end

  defp marked([], _look, _context), do: []

  defp marked(ring, look, context) do
    {width, line_type} = line(look)

    [
      %{
        places: placed(ring, context),
        fill: look.fill,
        outline: look.outline,
        stroke_width: width * @line_points_per_millimetre,
        dashes: Mark.line_dashes(line_type, width)
      }
    ]
  end

  # A mark's line, none where its width or its type is missing.
  defp line(%{line_width: width, line_type: line_type}) when is_number(width),
    do: {width, line_type}

  defp line(_look), do: {0.0, :none}

  # The ring's places in the panel's units.
  defp placed(ring, context) do
    {xs, ys} = Enum.unzip(ring)
    placed = Context.transform(context, DataFrame.new(x: floats(xs), y: floats(ys)))
    Enum.zip(DataFrame.pull(placed, :x), DataFrame.pull(placed, :y))
  end

  defp floats(values), do: Enum.map(values, fn value -> value / 1 end)

  # ggsketch's key (`GigSketch.KeySquare`): a square drawn by hand with the layer's strokes, filled
  # as the layer's marks are, its hachure lines 0.22 in apart, outlined in the key's line type.
  @doc false
  @spec draw_key(Sketch.t(), map()) :: [KeySquare.t()]
  def draw_key(sketch, key) do
    {fill, fill_opacity} = looked(Map.fetch!(key, :fill), Map.fetch!(key, :alpha))
    {color, color_opacity} = looked(Map.fetch!(key, :color), Map.fetch!(key, :alpha))
    width = millimetres(Map.fetch!(key, :linewidth))

    [
      %KeySquare{
        fill: fill,
        fill_opacity: fill_opacity,
        color: color,
        color_opacity: color_opacity,
        stroke_width: width * @line_points_per_millimetre,
        dashes: Mark.line_dashes(Map.fetch!(key, :linetype), width),
        sketch: %{sketch | hachure_gap: @key_gap}
      }
    ]
  end

  # As ggplot2 sizes a key whose drawing names no size: its line's width in millimetres, a missing
  # one 0.
  @doc false
  @spec key_size(map()) :: {float(), float()}
  def key_size(key) do
    side = millimetres(Map.fetch!(key, :linewidth)) * @points_per_millimetre
    {side, side}
  end

  defp millimetres(value) when is_number(value), do: value
  defp millimetres(_missing), do: 0.0
end

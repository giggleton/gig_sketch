defmodule GigSketch.Sketch do
  @moduledoc false

  # The sketch style: how gig_sketch's geoms and `theme_sketch()` draw the shapes Giggly hands a
  # style (`Giggly.Drawing.Style`), each by hand, in points from the box's bottom left, y up. The
  # geoms and the theme build it from their options; it is not API.
  #
  # Each shape is drawn as ggsketch 2.0.0 draws its kind, from what its drawings show:
  #
  #   * a line, a segment or an outline is `passes` strokes (`GigSketch.Rough`), each one stroke
  #     along the whole of it, a closed outline coming back near its start; a line's arrow is on
  #     the first stroke only;
  #   * a rectangle's, a polygon's or a path's fill is drawn first: `:hachure`, lines across it at
  #     `hachure_angle` degrees (`GigSketch.Hachure`), each one stroke of its own in the fill's
  #     colour `fill_weight` points wide, straight at a roughness of 0; `:cross_hatch`, those and
  #     the same at the angle plus 90; `:solid`, the fill inside the first outline stroke; a
  #     path's rings each outlined by hand, and filled together by its rule, a hole left clear;
  #   * a circle, a point's mark, is `passes` loops (`GigSketch.Rough.ellipse/4`) in its outline
  #     colour, or its fill's where it has no outline, and no fill, as ggsketch draws its points.
  #
  # `hachure_gap` is the hachure's gap in points, or `:auto`, ggsketch's rectangles' default, 15%
  # of the shape's smaller side between 0.04 and 0.4 inches, which gig_sketch takes for every
  # shape (ggsketch's polygons take 7% of the shape's diagonal in the panel's units, written as
  # inches). The strokes are seeded by `seed` and the shapes and box handed to `restyle/3`, so a
  # drawing is the same every time and two layers' shapes wobble differently (ggsketch's paths
  # all wobble alike).

  alias Giggly.Drawing.{Circle, Line, Path, Polygon, Rectangle, Segment}
  alias GigSketch.{Hachure, Rough}

  # ggsketch's fill weight, 0.5 millimetres, as Giggly writes a line's width in points.
  @default_fill_weight 0.5 * 72.27 / 25.4 / 96 * 72

  defstruct roughness: 1,
            bowing: 1,
            passes: 2,
            seed: 1,
            fill_style: :hachure,
            hachure_angle: 45,
            hachure_gap: :auto,
            fill_weight: @default_fill_weight

  @type fill_style :: :hachure | :cross_hatch | :solid

  @type t :: %__MODULE__{
          roughness: number(),
          bowing: number(),
          passes: pos_integer(),
          seed: integer(),
          fill_style: fill_style(),
          hachure_angle: number(),
          hachure_gap: number() | :auto,
          fill_weight: number()
        }

  @doc false
  @spec restyle(t(), [Giggly.Drawing.t()], {float(), float()}) :: [Giggly.Drawing.t()]
  def restyle(%__MODULE__{} = sketch, shapes, size) when is_list(shapes) do
    {drawn, _random} =
      Enum.flat_map_reduce(shapes, Rough.random(sketch.seed, {shapes, size}), fn shape, random ->
        sketched(shape, sketch, random)
      end)

    drawn
  end

  defp sketched(%Line{} = line, sketch, random) do
    {strokes, random} = Rough.path(line.points, settings(sketch), random)
    {stroked(strokes, line, line.color, line.opacity, line.arrow), random}
  end

  defp sketched(%Segment{} = segment, sketch, random) do
    {strokes, random} = Rough.line(segment.from, segment.to, settings(sketch), random)
    {stroked(strokes, segment, segment.color, segment.opacity, segment.arrow), random}
  end

  defp sketched(%Rectangle{} = rectangle, sketch, random) do
    corners = [
      {rectangle.xmin, rectangle.ymin},
      {rectangle.xmax, rectangle.ymin},
      {rectangle.xmax, rectangle.ymax},
      {rectangle.xmin, rectangle.ymax}
    ]

    filled([corners], :evenodd, rectangle, sketch, random)
  end

  defp sketched(%Polygon{} = polygon, sketch, random),
    do: filled([polygon.points], :evenodd, polygon, sketch, random)

  defp sketched(%Path{} = path, sketch, random),
    do: filled(path.rings, path.rule, path, sketch, random)

  defp sketched(%Circle{} = circle, sketch, random) do
    {strokes, random} =
      Rough.ellipse(
        {circle.x, circle.y},
        {circle.radius, circle.radius},
        settings(sketch),
        random
      )

    {color, opacity} =
      if circle.color == :none,
        do: {circle.fill, circle.fill_opacity},
        else: {circle.color, circle.color_opacity}

    {stroked(strokes, circle, color, opacity, :none), random}
  end

  # A closed shape of one or more rings: its fill, then each ring's outline strokes.
  defp filled(rings, rule, shape, sketch, random) do
    {outlines, random} =
      Enum.map_reduce(rings, random, fn ring, random ->
        Rough.ring(ring, settings(sketch), random)
      end)

    {fill, random} = fill(rings, rule, outlines, shape, sketch, random)

    {fill ++ stroked(Enum.concat(outlines), shape, shape.color, shape.color_opacity, :none),
     random}
  end

  defp fill(_rings, _rule, _outlines, %{fill: :none}, _sketch, random), do: {[], random}

  defp fill(_rings, _rule, [[outline | _rest]], shape, %{fill_style: :solid}, random) do
    {[
       %Polygon{points: outline, fill: shape.fill, fill_opacity: shape.fill_opacity, color: :none}
     ], random}
  end

  # Several rings filled solid inside each one's first stroke, together by the shape's rule.
  defp fill(_rings, rule, outlines, shape, %{fill_style: :solid}, random) do
    {[
       %Path{
         rings: Enum.map(outlines, fn [outline | _rest] -> outline end),
         rule: rule,
         fill: shape.fill,
         fill_opacity: shape.fill_opacity,
         color: :none
       }
     ], random}
  end

  defp fill(rings, rule, _outlines, shape, sketch, random) do
    gap =
      if sketch.hachure_gap == :auto, do: Hachure.default_gap(rings), else: sketch.hachure_gap

    angles =
      case sketch.fill_style do
        :hachure -> [sketch.hachure_angle]
        :cross_hatch -> [sketch.hachure_angle, sketch.hachure_angle + 90]
      end

    angles
    |> Enum.flat_map(fn angle -> Hachure.lines(rings, gap, angle, rule) end)
    |> Enum.flat_map_reduce(random, fn hachure, random ->
      hachure_line(hachure, shape, sketch, random)
    end)
  end

  # One hachure line, one stroke, straight at a roughness of 0 as ggsketch draws it.
  defp hachure_line({from, to}, shape, sketch, random) do
    {[stroke], random} =
      if sketch.roughness == 0,
        do: {[[from, to]], random},
        else: Rough.line(from, to, %{settings(sketch) | passes: 1}, random)

    line = %Line{
      points: stroke,
      color: shape.fill,
      opacity: shape.fill_opacity,
      stroke_width: sketch.fill_weight
    }

    {[line], random}
  end

  # The strokes as lines in the shape's look, the arrow on the first only; none for no colour.
  defp stroked(_strokes, _shape, :none, _opacity, _arrow), do: []

  defp stroked(strokes, shape, color, opacity, arrow) do
    strokes
    |> Enum.with_index()
    |> Enum.map(fn {stroke, index} ->
      %Line{
        points: stroke,
        color: color,
        opacity: opacity,
        stroke_width: shape.stroke_width,
        dashes: shape.dashes,
        line_end: shape.line_end,
        line_join: shape.line_join,
        mitre_limit: shape.mitre_limit,
        arrow: if(index == 0, do: arrow, else: :none)
      }
    end)
  end

  defp settings(sketch),
    do: %{roughness: sketch.roughness, bowing: sketch.bowing, passes: sketch.passes}

  defimpl Giggly.Drawing.Style do
    def restyle(sketch, shapes, size), do: GigSketch.Sketch.restyle(sketch, shapes, size)
  end
end

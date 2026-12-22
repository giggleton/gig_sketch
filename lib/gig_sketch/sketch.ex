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
  #     colour `fill_weight` points wide, steadier than an outline and straight at a roughness of
  #     0; `:cross_hatch`, those and the same at the angle plus 90; `:dashed` and `:dots`, each
  #     line dashed or dotted, steadier still; `:zigzag` and `:zigzag_line`, the lines joined, a
  #     join only where it stays inside; `:stipple`, dots at random places inside, more the
  #     smaller the gap; `:solid`, the fill inside the first outline stroke; a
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
  # A dash and the space after it as shares of the gap, and a dot's radius, as ggsketch's
  # drawings show them (the plan's "Group 2"); how rough a fill's line, a dash and a dot are
  # drawn, times the sketch's roughness, calibrated against ggsketch's.
  @dash_share 0.8
  @dot_share 0.15
  @line_wobble 0.3
  @dash_wobble 0.2
  @dot_wobble 0.25
  # A stipple's dots: how many to the gap's square, at most how many, their radius as a share of
  # the gap, as ggsketch's drawings show them, and how rough, calibrated against ggsketch's.
  @stipple_density 1.1
  @stipple_most 3000
  @stipple_share 0.12
  @stipple_wobble 0.3

  defstruct roughness: 1,
            bowing: 1,
            passes: 2,
            seed: 1,
            fill_style: :hachure,
            hachure_angle: 45,
            hachure_gap: :auto,
            fill_weight: @default_fill_weight

  @type fill_style ::
          :hachure | :cross_hatch | :dots | :dashed | :zigzag | :zigzag_line | :stipple | :solid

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

  # Stipple: as many places as `@stipple_density` times the shape's box's area over the gap
  # squared, at most `@stipple_most`, each uniformly random in the box, a dot `@stipple_share` of
  # the gap in radius at each one inside the shape by its rule (the plan's "Group 2").
  defp fill(rings, rule, _outlines, shape, %{fill_style: :stipple} = sketch, random) do
    gap = gap(rings, sketch)
    corners = List.flatten(rings)
    {left, right} = corners |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
    {bottom, top} = corners |> Enum.map(fn {_x, y} -> y end) |> Enum.min_max()

    count =
      min(@stipple_most, floor(@stipple_density * (right - left) * (top - bottom) / gap ** 2))

    {places, random} =
      Enum.map_reduce(1..count//1, random, fn _index, random ->
        {across, random} = :rand.uniform_s(random)
        {up, random} = :rand.uniform_s(random)
        {{left + across * (right - left), bottom + up * (top - bottom)}, random}
      end)

    places
    |> Enum.filter(fn place -> Hachure.covers?(rings, place, rule) end)
    |> Enum.flat_map_reduce(random, fn place, random ->
      dot(place, @stipple_share * gap, @stipple_wobble, shape, sketch, random)
    end)
  end

  defp fill(rings, rule, _outlines, shape, sketch, random) do
    gap = gap(rings, sketch)

    angles =
      case sketch.fill_style do
        :cross_hatch -> [sketch.hachure_angle, sketch.hachure_angle + 90]
        _one_way -> [sketch.hachure_angle]
      end

    angles
    |> Enum.flat_map(fn angle -> Hachure.lines(rings, gap, angle, rule) end)
    |> hatched(gap, {rings, rule}, shape, sketch, random)
  end

  # The hachure lines as the fill style draws them. `:zigzag`, each line and a join from its end to
  # the next one's start; `:zigzag_line`, one stroke through them all, every other one turned
  # round. Either way a join is drawn only where it stays inside the shape, and `:zigzag_line`'s
  # stroke breaks where one would leave it: ggsketch joins the lines in order whatever the shape,
  # so its joins cross a notch or a hole (the plan's "Group 2").
  defp hatched(hachures, _gap, {rings, rule}, shape, %{fill_style: :zigzag} = sketch, random) do
    joins =
      hachures
      |> Enum.zip_with(Enum.drop(hachures, 1), fn {_start, finish}, {next, _next_finish} ->
        {finish, next}
      end)
      |> Enum.filter(fn join -> Hachure.inside?(rings, join, rule) end)

    Enum.flat_map_reduce(hachures ++ joins, random, fn {from, to}, random ->
      fill_stroke([from, to], @line_wobble, shape, sketch, random)
    end)
  end

  defp hatched(hachures, _gap, {rings, rule}, shape, %{fill_style: :zigzag_line} = sketch, random) do
    hachures
    |> Enum.with_index()
    |> Enum.map(fn
      {{from, to}, index} when rem(index, 2) == 0 -> [from, to]
      {{from, to}, _odd} -> [to, from]
    end)
    |> Enum.reduce([], fn
      [start, _finish] = line, [[last | _before] = run | runs] = all ->
        if Hachure.inside?(rings, {last, start}, rule),
          do: [Enum.reverse(line, run) | runs],
          else: [Enum.reverse(line) | all]

      line, [] ->
        [Enum.reverse(line)]
    end)
    |> Enum.reverse()
    |> Enum.flat_map_reduce(random, fn run, random ->
      fill_stroke(Enum.reverse(run), @line_wobble, shape, sketch, random)
    end)
  end

  defp hatched(hachures, gap, _region, shape, sketch, random) do
    Enum.flat_map_reduce(hachures, random, fn hachure, random ->
      along(hachure, gap, shape, sketch, random)
    end)
  end

  # What one hachure line draws: itself; dashes `@dash_share` of the gap long with as long a
  # space between, from its start, the last cut off at its end; or dots `@dot_share` of the gap
  # in radius, as many as the gap goes into its length, rounded up, spread evenly from its start
  # to its end, one in its middle when the gap is longer, each one loop.
  defp along({from, to}, _gap, shape, %{fill_style: style} = sketch, random)
       when style in [:hachure, :cross_hatch],
       do: fill_stroke([from, to], @line_wobble, shape, sketch, random)

  defp along({from, to}, gap, shape, %{fill_style: :dashed} = sketch, random) do
    length = distance(from, to)
    dash = @dash_share * gap

    0.0
    |> Stream.iterate(fn start -> start + 2 * dash end)
    |> Enum.take_while(fn start -> start < length end)
    |> Enum.flat_map_reduce(random, fn start, random ->
      fill_stroke(
        [
          between(from, to, start / length),
          between(from, to, min(start + dash, length) / length)
        ],
        @dash_wobble,
        shape,
        sketch,
        random
      )
    end)
  end

  defp along({from, to}, gap, shape, %{fill_style: :dots} = sketch, random) do
    count = ceil(distance(from, to) / gap)

    places =
      if count == 1,
        do: [between(from, to, 0.5)],
        else: Enum.map(0..(count - 1)//1, fn index -> between(from, to, index / (count - 1)) end)

    Enum.flat_map_reduce(places, random, fn place, random ->
      dot(place, @dot_share * gap, @dot_wobble, shape, sketch, random)
    end)
  end

  # One dot of a fill: a loop round its place, as rough as the sketch times `wobble`.
  defp dot(place, radius, wobble, shape, sketch, random) do
    {[loop], random} =
      Rough.ellipse(
        place,
        {radius, radius},
        %{settings(sketch) | passes: 1, roughness: wobble * sketch.roughness},
        random
      )

    {[fill_line(loop, shape, sketch)], random}
  end

  defp gap(rings, %{hachure_gap: :auto}), do: Hachure.default_gap(rings)
  defp gap(_rings, %{hachure_gap: gap}), do: gap

  # One stroke of a fill through its points, straight at a roughness of 0 as ggsketch draws it,
  # otherwise as rough as the sketch times `wobble`.
  defp fill_stroke(points, wobble, shape, sketch, random) do
    {[stroke], random} =
      if sketch.roughness == 0,
        do: {[points], random},
        else:
          Rough.path(
            points,
            %{settings(sketch) | passes: 1, roughness: wobble * sketch.roughness},
            random
          )

    {[fill_line(stroke, shape, sketch)], random}
  end

  defp fill_line(stroke, shape, sketch) do
    %Line{
      points: stroke,
      color: shape.fill,
      opacity: shape.fill_opacity,
      stroke_width: sketch.fill_weight
    }
  end

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)

  defp between({from_x, from_y}, {to_x, to_y}, share),
    do: {from_x + share * (to_x - from_x), from_y + share * (to_y - from_y)}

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

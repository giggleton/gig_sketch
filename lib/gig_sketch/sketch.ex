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
  #     smaller the gap; `:pencil_shade`, the lines and a sparser set a little steeper, each
  #     turned a little, cut short at both ends and drawn twice as smooth bows, bowed even at a
  #     roughness of 0, as ggsketch's are; `:scribble`, the lines each shifted and turned a little,
  #     their ends drawn back at random, chained there and back as one stroke with sharp turns,
  #     loose even at a roughness of 0, as ggsketch's are; `:watercolor`, six washes of the fill,
  #     each the shape a little smaller and its corners moved a little, cut to the shape, then
  #     specks, whatever the hatching's options, as ggsketch's; `:solid`, the fill inside the first
  #     outline stroke; a path's rings each outlined by hand, and filled together by its rule, a
  #     hole left clear;
  #   * a rectangle is its four corners, or, with a `corner_radius` above 0, a polygon rounded as
  #     ggsketch rounds its, each corner a quarter of an ellipse that share of half its width
  #     across and of half its height up, so its outline and every fill follow the rounding;
  #   * a circle, a point's mark, is `passes` loops (`GigSketch.Rough.ellipse/4`) in its outline
  #     colour, or its fill's where it has no outline, and no fill, as ggsketch draws its points;
  #   * an oval (`GigSketch.Oval`), a sketched circle's or ellipse's mark, is `passes` loops
  #     (`GigSketch.Rough.loop/4`) in its outline colour round its fill, drawn as a polygon's is
  #     inside the ellipse through `@oval_places` places round it, as ggsketch fills its ellipses,
  #     the `:solid` one inside the first loop.
  #
  # `hachure_gap` is the hachure's gap in points, or `:auto`, ggsketch's rectangles' default, 15%
  # of the shape's smaller side between 0.04 and 0.4 inches, which gig_sketch takes for every
  # shape (ggsketch's polygons take 7% of the shape's diagonal in the panel's units, written as
  # inches). The strokes are seeded by `seed` and the shapes and box handed to `restyle/3`, so a
  # drawing is the same every time and two layers' shapes wobble differently (ggsketch's paths
  # all wobble alike).

  alias Giggly.Drawing.{Circle, Line, Path, Polygon, Rectangle, Segment}
  alias GigSketch.{Hachure, Oval, Rough}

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
  # A pencil shade, as ggsketch's drawings show it: its second lines' turn from the first in
  # degrees and their spacing in gaps; how far a line's slope strays, as a share of it (a standard
  # deviation); how much of its length each end is cut back at most; its two strokes' bow, a
  # standard deviation per root point of length, times the roughness but never less than
  # `@pencil_least_roughness`.
  @pencil_turn 18.3
  @pencil_spread 1.75
  @pencil_slant 0.125
  @pencil_trim 0.18
  @pencil_bow 0.1
  @pencil_least_roughness 0.8
  # A scribble's lines, as ggsketch's drawings show them: how far each is shifted across itself in
  # points and turned in degrees (standard deviations), times (14 + roughness²) / 15 but never
  # less, ggsketch's growth at roughnesses of 1, 2 and 4.
  @scribble_shift 1.3
  @scribble_turn 0.5
  # How far back, as a share of the gap, a scribble line's ends may be drawn: ggsketch's ends stray
  # past the outline by a standard deviation of 0.12 to 0.17 of the gap, as a uniform share of half
  # the gap does.
  @scribble_trim 0.5
  # How much longer or shorter than a scribble line its turned run may be, as a share of the line,
  # or the line is kept as it was.
  @scribble_change 0.1
  # The points' spacing along a pencil shade's or a scribble's stroke, as ggsketch's.
  @freehand_step 7.2
  # A watercolour, as ggsketch's: how many washes, the shape scaled about the mean of its corners
  # from the largest down to the smallest evenly, each corner moved either way along each axis by
  # up to a share of the box's diagonal, each wash as opaque as a share of the fill; its specks,
  # as many as the density times the shape's area over the diagonal squared, their radii from the
  # smallest to the largest share of the diagonal, each as opaque as a share of the fill.
  # How many places each of a rounded rectangle's corners is drawn through, as ggsketch's, one
  # every 18°.
  @corner_points 6
  # How many places round an oval its fill is drawn inside, as ggsketch's.
  @oval_places 64
  @wash_count 6
  @wash_largest 1.05
  @wash_smallest 0.72
  @wash_jitter 0.02
  @wash_opacity 0.13
  @speck_density 480
  @speck_smallest 0.003
  @speck_largest 0.008
  @speck_opacity 0.18

  defstruct roughness: 1,
            bowing: 1,
            passes: 2,
            seed: 1,
            fill_style: :hachure,
            hachure_angle: 45,
            hachure_gap: :auto,
            fill_weight: @default_fill_weight,
            corner_radius: 0

  @type fill_style ::
          :hachure
          | :cross_hatch
          | :dots
          | :dashed
          | :zigzag
          | :zigzag_line
          | :stipple
          | :pencil_shade
          | :scribble
          | :watercolor
          | :solid

  @type t :: %__MODULE__{
          roughness: number(),
          bowing: number(),
          passes: pos_integer(),
          seed: integer(),
          fill_style: fill_style(),
          hachure_angle: number(),
          hachure_gap: number() | :auto,
          fill_weight: number(),
          corner_radius: number()
        }

  @doc false
  @spec restyle(t(), [Giggly.Drawing.t() | Oval.t()], {float(), float()}) :: [Giggly.Drawing.t()]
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

  defp sketched(%Rectangle{} = rectangle, sketch, random),
    do: filled([rounded(rectangle, sketch.corner_radius)], :evenodd, rectangle, sketch, random)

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

  defp sketched(%Oval{} = oval, sketch, random) do
    centre = {oval.x, oval.y}
    radii = {oval.radius_x, oval.radius_y}
    {strokes, random} = Rough.loop(centre, radii, settings(sketch), random)
    painted([ellipse(centre, radii)], :evenodd, [strokes], oval, sketch, random)
  end

  # `@oval_places` places evenly round an ellipse, from its right anticlockwise.
  defp ellipse({centre_x, centre_y}, {radius_x, radius_y}) do
    Enum.map(0..(@oval_places - 1), fn step ->
      angle = 2 * :math.pi() * step / @oval_places
      {centre_x + radius_x * :math.cos(angle), centre_y + radius_y * :math.sin(angle)}
    end)
  end

  # A rectangle's corners in order from its `xmin` and `ymin`, each rounded as ggsketch rounds
  # them: a quarter of an ellipse `share` of half the rectangle's width across and of half its
  # height up, drawn through `@corner_points` places evenly round it. A place given twice running,
  # every corner's at a share of 0 and where two corners meet at 1, is given once, so a share of 0
  # draws the four corners alone. A rectangle given from its right or its top has its across or up
  # below 0, which turns each corner's quarter to face its own corner still.
  defp rounded(rectangle, share) do
    %{xmin: left, xmax: right, ymin: bottom, ymax: top} = rectangle
    {across, up} = {share * (right - left) / 2, share * (top - bottom) / 2}

    [
      {{left + across, bottom + up}, 180},
      {{right - across, bottom + up}, -90},
      {{right - across, top - up}, 0},
      {{left + across, top - up}, 90}
    ]
    |> Enum.flat_map(fn {{centre_x, centre_y}, start} ->
      Enum.map(0..(@corner_points - 1), fn step ->
        angle = (start + step * 90 / (@corner_points - 1)) * :math.pi() / 180
        {centre_x + across * :math.cos(angle), centre_y + up * :math.sin(angle)}
      end)
    end)
    |> distinct()
  end

  # A ring's places, each given once where it follows the same place, within a millionth of a
  # point, the last where it is the first.
  defp distinct([first | _rest] = ring) do
    kept =
      Enum.reduce(ring, [], fn place, kept ->
        if kept != [] and same?(place, hd(kept)), do: kept, else: [place | kept]
      end)

    case Enum.reverse(kept) do
      [_only] = once -> once
      places -> if same?(List.last(places), first), do: Enum.drop(places, -1), else: places
    end
  end

  defp same?({x, y}, {other_x, other_y}),
    do: abs(x - other_x) <= 1.0e-6 and abs(y - other_y) <= 1.0e-6

  # A closed shape of one or more rings: its fill, then each ring's outline strokes.
  defp filled(rings, rule, shape, sketch, random) do
    {outlines, random} =
      Enum.map_reduce(rings, random, fn ring, random ->
        Rough.ring(ring, settings(sketch), random)
      end)

    painted(rings, rule, outlines, shape, sketch, random)
  end

  # A closed shape's fill inside its rings, then `outlines`, each ring's strokes.
  defp painted(rings, rule, outlines, shape, sketch, random) do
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

  # Watercolour: `@wash_count` washes by `washed/6`, each a path of the rings where it overlaps
  # the shape, so none spills past the outline as ggsketch's outer ones do; then the specks,
  # places uniformly over the box, each a circle of a uniform radius, kept where it lies wholly
  # inside, drawn whether kept or not so the count is the box's (the plan's "Group 2").
  defp fill(rings, rule, _outlines, shape, %{fill_style: :watercolor}, random) do
    points = Enum.concat(rings)
    {low_x, high_x} = points |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
    {low_y, high_y} = points |> Enum.map(fn {_x, y} -> y end) |> Enum.min_max()
    diagonal = distance({low_x, low_y}, {high_x, high_y})
    count = length(points)

    centre =
      {Enum.sum_by(points, fn {x, _y} -> x end) / count,
       Enum.sum_by(points, fn {_x, y} -> y end) / count}

    {washes, random} =
      Enum.map_reduce(0..(@wash_count - 1), random, fn index, random ->
        scale = @wash_largest - index * (@wash_largest - @wash_smallest) / (@wash_count - 1)
        washed({rings, rule}, centre, scale, diagonal, shape, random)
      end)

    specks =
      if diagonal == 0,
        do: 0,
        else: floor(@speck_density * Hachure.area(rings, rule) / diagonal ** 2)

    {specks, random} =
      Enum.flat_map_reduce(1..specks//1, random, fn _index, random ->
        {across, random} = :rand.uniform_s(random)
        {up, random} = :rand.uniform_s(random)
        {size, random} = :rand.uniform_s(random)
        place = {low_x + across * (high_x - low_x), low_y + up * (high_y - low_y)}
        radius = (@speck_smallest + size * (@speck_largest - @speck_smallest)) * diagonal
        {speck(place, radius, {rings, rule}, shape), random}
      end)

    {Enum.reject(washes, fn wash -> wash.rings == [] end) ++ specks, random}
  end

  # Scribble: the hachure lines, each shifted and turned a little by `scribbled/5`, chained one way
  # and back as `:zigzag_line`'s are, each chain one stroke (the plan's "Group 2").
  defp fill(rings, rule, _outlines, shape, %{fill_style: :scribble} = sketch, random) do
    gap = gap(rings, sketch)

    {lines, random} =
      rings
      |> Hachure.lines(gap, sketch.hachure_angle, rule)
      |> Enum.map_reduce(random, fn line, random ->
        scribbled(line, gap, {rings, rule}, sketch, random)
      end)

    strokes =
      lines
      |> chained({rings, rule})
      |> Enum.map(fn chain -> fill_line(traced(chain), shape, sketch) end)

    {strokes, random}
  end

  # Pencil shading: the hachure lines at the angle, and at the angle plus `@pencil_turn`
  # `@pencil_spread` gaps apart, each shaded by `shaded/7` (the plan's "Group 2").
  defp fill(rings, rule, _outlines, shape, %{fill_style: :pencil_shade} = sketch, random) do
    gap = gap(rings, sketch)
    angle = sketch.hachure_angle

    [{angle, gap}, {angle + @pencil_turn, @pencil_spread * gap}]
    |> Enum.flat_map(fn {degrees, spacing} ->
      rings
      |> Hachure.lines(spacing, degrees, rule)
      |> Enum.map(fn line -> {line, degrees} end)
    end)
    |> Enum.flat_map_reduce(random, fn {line, degrees}, random ->
      shaded(line, degrees, {rings, rule}, shape, sketch, random)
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

  defp hatched(hachures, _gap, region, shape, %{fill_style: :zigzag_line} = sketch, random) do
    hachures
    |> chained(region)
    |> Enum.flat_map_reduce(random, fn run, random ->
      fill_stroke(run, @line_wobble, shape, sketch, random)
    end)
  end

  defp hatched(hachures, gap, _region, shape, sketch, random) do
    Enum.flat_map_reduce(hachures, random, fn hachure, random ->
      along(hachure, gap, shape, sketch, random)
    end)
  end

  # Lines chained one way and back: every other one reversed, each joined to the one before where
  # the join stays inside the shape, as many chains as joins that would not, each its corners.
  defp chained(hachures, {rings, rule}) do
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
    |> Enum.map(&Enum.reverse/1)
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

  # One pencil line: its slope scaled by a random factor about 1, `@pencil_slant` its standard
  # deviation, so a level or upright line keeps its angle; turned so about its middle and cut to
  # the run of it inside the shape that holds the middle (none should the turned line miss the
  # shape, which one through a place inside it cannot); each end cut back by a random share of its
  # length up to `@pencil_trim`; and drawn twice between those ends, each stroke one smooth bow.
  defp shaded({from, to}, degrees, {rings, rule}, shape, sketch, random) do
    middle = between(from, to, 0.5)
    {slant, random} = :rand.normal_s(random)
    radians = degrees * :math.pi() / 180

    slanted =
      :math.atan2((1 + @pencil_slant * slant) * :math.sin(radians), :math.cos(radians)) * 180 /
        :math.pi()

    rings
    |> Hachure.across(middle, slanted, rule)
    |> Enum.sort_by(fn {start, finish} ->
      distance(start, middle) + distance(middle, finish) - distance(start, finish)
    end)
    |> Enum.take(1)
    |> Enum.flat_map_reduce(random, fn {start, finish}, random ->
      {head, random} = :rand.uniform_s(random)
      {tail, random} = :rand.uniform_s(random)
      from = between(start, finish, @pencil_trim * head)
      to = between(start, finish, 1 - @pencil_trim * tail)
      {first, random} = bowed(from, to, {rings, rule}, sketch, random)
      {second, random} = bowed(from, to, {rings, rule}, sketch, random)
      {[fill_line(first, shape, sketch), fill_line(second, shape, sketch)], random}
    end)
  end

  # One smooth stroke between two places: a quadratic curve whose control lies off the line at a
  # random share of its way along, so the stroke bows out most a quarter to three quarters along,
  # by a normal amount, `@pencil_bow` times the root of its length its standard deviation, times
  # the roughness, toward the other side where its peak would leave the shape (a line along the
  # outline); a point every `@freehand_step` points, and one at least between its ends.
  defp bowed({from_x, from_y} = from, {to_x, to_y} = to, {rings, rule}, sketch, random) do
    length = distance(from, to)
    {height, random} = :rand.normal_s(random)
    {share, random} = :rand.uniform_s(random)

    bow =
      2 * height * @pencil_bow * :math.sqrt(length) *
        max(sketch.roughness, @pencil_least_roughness)

    {along_x, along_y} = between(from, to, share)
    {off_x, off_y} = {-bow * (to_y - from_y) / length, bow * (to_x - from_x) / length}

    control =
      if Hachure.covers?(rings, curve(from, {along_x + off_x, along_y + off_y}, to, 0.5), rule),
        do: {along_x + off_x, along_y + off_y},
        else: {along_x - off_x, along_y - off_y}

    count = max(2, ceil(length / @freehand_step))
    {Enum.map(0..count, fn index -> curve(from, control, to, index / count) end), random}
  end

  defp curve({from_x, from_y}, {control_x, control_y}, {to_x, to_y}, time) do
    {(1 - time) ** 2 * from_x + 2 * time * (1 - time) * control_x + time ** 2 * to_x,
     (1 - time) ** 2 * from_y + 2 * time * (1 - time) * control_y + time ** 2 * to_y}
  end

  # One wash: the shape scaled about its centre, each corner then moved along each axis by a
  # uniform amount up to `@wash_jitter` of the diagonal either way, cut to the shape and filled
  # with no outline at `@wash_opacity` of the fill's opacity.
  defp washed({rings, rule}, {centre_x, centre_y}, scale, diagonal, shape, random) do
    reach = @wash_jitter * diagonal

    {moved, random} =
      Enum.map_reduce(rings, random, fn ring, random ->
        Enum.map_reduce(ring, random, fn {x, y}, random ->
          {across, random} = :rand.uniform_s(random)
          {up, random} = :rand.uniform_s(random)

          {{centre_x + scale * (x - centre_x) + (2 * across - 1) * reach,
            centre_y + scale * (y - centre_y) + (2 * up - 1) * reach}, random}
        end)
      end)

    wash = %Path{
      rings: Hachure.overlap(moved, rule, rings, rule),
      fill: shape.fill,
      fill_opacity: @wash_opacity * shape.fill_opacity,
      color: :none
    }

    {wash, random}
  end

  # One speck: a circle with no outline at `@speck_opacity` of the fill's opacity, or none where
  # it would not lie wholly inside the shape.
  defp speck({x, y} = place, radius, {rings, rule}, shape) do
    if Hachure.clear?(rings, place, radius, rule),
      do: [
        %Circle{
          x: x,
          y: y,
          radius: radius,
          fill: shape.fill,
          fill_opacity: @speck_opacity * shape.fill_opacity,
          color: :none
        }
      ],
      else: []
  end

  # One scribble line: shifted across itself by a normal amount, `@scribble_shift` points its
  # standard deviation, and turned about its middle by one, `@scribble_turn` degrees, each times
  # (14 + roughness²) / 15 but never less, and cut to the run of the shape through the shifted
  # middle, or kept as it was where the line so moved misses the shape or its run there is longer
  # or shorter than it by more than `@scribble_change` of it, as a line along an edge is, turned
  # across it, or one along a notch's floor, shifted out of the notch; then each
  # end drawn back by a uniform share of `@scribble_trim` of the gap, a quarter of the line at
  # most, so the ends stray as ggsketch's do past the outline, and the joins between them slant.
  defp scribbled({{from_x, from_y} = from, {to_x, to_y} = to}, gap, {rings, rule}, sketch, random) do
    weight = max(1, (14 + sketch.roughness ** 2) / 15)
    {shift, random} = :rand.normal_s(random)
    {turn, random} = :rand.normal_s(random)
    length = distance(from, to)
    {middle_x, middle_y} = between(from, to, 0.5)
    across = shift * @scribble_shift * weight / length

    middle =
      {middle_x - across * (to_y - from_y), middle_y + across * (to_x - from_x)}

    degrees =
      :math.atan2(to_y - from_y, to_x - from_x) * 180 / :math.pi() +
        turn * @scribble_turn * weight

    runs =
      rings
      |> Hachure.across(middle, degrees, rule)
      |> Enum.sort_by(fn {start, finish} ->
        distance(start, middle) + distance(middle, finish) - distance(start, finish)
      end)
      |> Enum.take(1)
      |> Enum.filter(fn {start, finish} ->
        abs(distance(start, finish) - length) <= @scribble_change * length
      end)

    {start, finish} =
      case runs do
        [run] -> run
        [] -> {from, to}
      end

    most = min(@scribble_trim * gap, distance(start, finish) / 4)
    {head, random} = :rand.uniform_s(random)
    {tail, random} = :rand.uniform_s(random)
    {{toward(start, finish, head * most), toward(finish, start, tail * most)}, random}
  end

  # The place a distance from one place toward another, never the same place: no hachure line or
  # run of one has no length.
  defp toward(from, to, along), do: between(from, to, along / distance(from, to))

  # One stroke through a chain's corners, straight between them, a point every `@freehand_step`
  # points or less.
  defp traced([first | _rest] = corners) do
    points =
      corners
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.flat_map(fn [from, to] -> straight(from, to) end)

    [first | points]
  end

  # The places every `@freehand_step` points or less from one place to another, the first left
  # out.
  defp straight(from, to) do
    steps = max(1, ceil(distance(from, to) / @freehand_step))
    Enum.map(1..steps, fn index -> between(from, to, index / steps) end)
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

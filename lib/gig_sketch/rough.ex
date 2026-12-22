defmodule GigSketch.Rough do
  @moduledoc false

  # The hand-drawn geometry, in points, y up: a straight line drawn as wobbled strokes, an
  # ellipse drawn as a loop that overruns its start, each worked out from Wood et al., "Sketchy
  # Rendering for Information Visualization" (TVCG 18(12), 2012, §4), never from ggsketch's or
  # rough.js's code. Its reaches are set so its strokes stray as far as ggsketch 2.0.0's do,
  # measured from ggsketch's drawings (the plan's "Step 3 measurements").
  #
  # A line from A to B is each pass one stroke through four vertices joined by a Catmull-Rom
  # spline: A and B each moved within a disc; a vertex half way along moved across the
  # line by the bow; a vertex three quarters along, its place along the line within a tenth of
  # the line either side, moved across the line. Every reach is in points per `roughness` times
  # the square root of the line's length in inches, since ggsketch's strokes stray in proportion
  # to both, and the bow's times `bowing` too; a roughness of 0 draws every pass straight along
  # the line. A stroke is sampled 10 times an inch of line, as ggsketch's are.
  #
  # A path is each pass one stroke too, each segment drawn as a line from the corner it starts
  # at, moved once and shared by the two segments that meet there, so a corner stays a corner as
  # ggsketch's do; a corner moves as far as the shorter of its segments' ends would. A ring is a
  # path round its corners and back to the first, moved afresh there, so the loop need not quite
  # close. ggsketch's paths of several segments stray a little less (the plan's "Paths").
  #
  # An ellipse is each pass one stroke through vertices round its centre, each moved out or in by
  # up to its reach, which is in points per `roughness` whatever the ellipse's size, as
  # ggsketch's points' spread is; the stroke starts at a random angle and turns a full circle and
  # up to a fifth of one more, so it overruns its start, Wood's tail.
  #
  # An oval's loop, a sketched circle's or ellipse's outline, is drawn as ggsketch 2.0.0's drawings
  # of them show it: each pass a polyline, straight between its vertices, as many as half a circle
  # of the ellipse's root-mean-square radius holds `@loop_spacing` points apart, between
  # `@fewest_loop_vertices` and `@most_loop_vertices`, evenly spaced from one step past its right,
  # a later pass's half a step on, each turned by up to half a step either way, even at a roughness
  # of 0, then moved within a disc of `@loop_reach` points per `roughness`, uniformly in direction
  # and distance; it ends on its second vertex, so its last side crosses back over its first.
  #
  # The randomness is `:rand`'s state passed in and handed back, never the process's, so the same
  # state draws the same strokes; `random/2` seeds one from a seed and any term the drawing mixes
  # in, by `:erlang.phash2/1`, which is the same on every machine and release.

  @typedoc "A place in points from the box's bottom left, y up."
  @type point :: {float(), float()}

  @typedoc "A stroke: the points a polyline runs through."
  @type stroke :: [point()]

  @typedoc "The sketch's settings: how rough, how bowed and how many strokes."
  @type settings :: %{
          required(:roughness) => number(),
          required(:bowing) => number(),
          required(:passes) => pos_integer()
        }

  @points_per_inch 72.0
  @samples_per_inch 10
  # Reaches in points per roughness times the square root of the line's length in inches,
  # calibrated against ggsketch's level lines (the plan's "Wobble band").
  @end_reach 3.3
  @turn_reach 0.5
  @bow_reach 3.5
  # The three-quarter vertex's place along the line moves this far either side.
  @along_reach 0.05
  # An ellipse's vertices' reach in points per roughness, the vertices per point of its
  # circumference, the fewest it takes, the samples between two vertices, and how far past a full
  # turn a stroke may run.
  @radial_reach 5.0
  @vertex_spacing 18.0
  @fewest_vertices 8
  @samples_per_span 3
  @overrun 0.2
  # An oval's loop: its vertices' spacing, in points, the fewest and most it takes, and their reach
  # in points per roughness, as ggsketch's drawings show them.
  @loop_spacing 7.2
  @fewest_loop_vertices 10
  @most_loop_vertices 200
  @loop_reach 7.2

  @doc false
  @spec random(integer(), term()) :: :rand.state()
  def random(seed, term) when is_integer(seed),
    do: :rand.seed_s(:exsss, {seed, :erlang.phash2(term), 0x5EED})

  @doc false
  @spec line(point(), point(), settings(), :rand.state()) :: {[stroke()], :rand.state()}
  def line(from, to, settings, random), do: path([from, to], settings, random)

  @doc false
  # A path through the points, each pass one stroke along all of it.
  @spec path([point()], settings(), :rand.state()) :: {[stroke()], :rand.state()}
  def path([_first | _rest] = points, %{passes: passes} = settings, random)
      when is_integer(passes) and passes > 0 do
    Enum.map_reduce(1..passes//1, random, fn _pass, random ->
      path_stroke(points, settings, random)
    end)
  end

  @doc false
  # A closed ring through the points, each pass one stroke round it and back to its start, the
  # start moved afresh where the stroke comes back to it, so the loop need not quite close.
  @spec ring([point()], settings(), :rand.state()) :: {[stroke()], :rand.state()}
  def ring([first | _rest] = points, settings, random),
    do: path(points ++ [first], settings, random)

  defp path_stroke(points, settings, random) do
    case Enum.dedup(points) do
      [only] ->
        {[float_point(only), float_point(List.last(points))], random}

      [first | rest] = corners ->
        lengths = Enum.zip_with(corners, rest, &distance/2)
        reaches = corner_reaches(lengths, settings.roughness)
        {start_offset, random} = disc(hd(reaches), random)

        {spans, random} =
          [corners, rest, lengths, tl(reaches)]
          |> Enum.zip_with(fn [from, to, length, reach] -> {from, to, length, reach} end)
          |> Enum.flat_map_reduce(random, fn span, random ->
            span_vertices(span, settings, random)
          end)

        {joined(moved(first, start_offset), spans), random}
    end
  end

  # Each segment splined on its own from the moved corner it starts at, sampled 10 times an inch,
  # and the segments joined at their shared corners, so a corner stays a corner, as ggsketch's do.
  defp joined(start, spans) do
    {strokes, _end} =
      Enum.map_reduce(spans, start, fn {[bow, turn, finish], length}, from ->
        samples = max(2, round(length / @points_per_inch * @samples_per_inch))
        {sample([from, bow, turn, finish], samples), finish}
      end)

    [first | rest] = strokes
    first ++ Enum.flat_map(rest, &tl/1)
  end

  # How far each corner's end may move: as its segment's end, or at a corner between two, as the
  # shorter's, so a short segment beside a long one keeps its size.
  defp corner_reaches(lengths, roughness) do
    reaches = Enum.map(lengths, fn length -> @end_reach * scale(length, roughness) end)
    [hd(reaches) | Enum.zip_with(reaches, tl(reaches) ++ [List.last(reaches)], &min/2)]
  end

  # One segment's vertices after its start, with its length: the bowed middle, the turned vertex
  # three quarters along and its moved end; each reach in proportion to the square root of its
  # length.
  defp span_vertices(
         {{from_x, from_y} = from, {to_x, to_y} = to, length, reach},
         settings,
         random
       ) do
    scale = scale(length, settings.roughness)
    along = {(to_x - from_x) / length, (to_y - from_y) / length}
    across = {-elem(along, 1), elem(along, 0)}

    {finish_offset, random} = disc(reach, random)
    {bow, random} = symmetric(@bow_reach * settings.bowing * scale, random)
    {shift, random} = symmetric(@along_reach, random)
    {turn, random} = symmetric(@turn_reach * scale, random)

    {[
       {[
          moved(on_line(from, along, length * 0.5), scaled(across, bow)),
          moved(on_line(from, along, length * (0.75 + shift)), scaled(across, turn)),
          moved(to, finish_offset)
        ], length}
     ], random}
  end

  defp scale(length, roughness), do: roughness * :math.sqrt(length / @points_per_inch)

  @doc false
  @spec ellipse(point(), {number(), number()}, settings(), :rand.state()) ::
          {[stroke()], :rand.state()}
  def ellipse(centre, {radius_x, radius_y} = radii, %{passes: passes} = settings, random)
      when radius_x >= 0 and radius_y >= 0 and is_integer(passes) and passes > 0 do
    Enum.map_reduce(1..passes//1, random, fn _pass, random ->
      ellipse_stroke(centre, radii, settings, random)
    end)
  end

  defp ellipse_stroke({centre_x, centre_y}, {radius_x, radius_y}, settings, random) do
    circumference = ellipse_circumference(radius_x, radius_y)
    per_turn = max(@fewest_vertices, round(circumference / @vertex_spacing))
    {start, random} = uniform(random)
    {overrun, random} = uniform(random)
    turn = 2 * :math.pi() * (1 + @overrun * overrun)
    count = round(per_turn * turn / (2 * :math.pi())) + 1
    reach = @radial_reach * settings.roughness

    # A vertex before the first and one after the last, on the curve too, so the spline leaves
    # and reaches its ends along the ellipse.
    {vertices, random} =
      Enum.map_reduce(-1..count//1, random, fn index, random ->
        angle = 2 * :math.pi() * start + turn * index / (count - 1)
        {wobble, random} = symmetric(reach, random)

        {{centre_x + (radius_x + wobble) * :math.cos(angle),
          centre_y + (radius_y + wobble) * :math.sin(angle)}, random}
      end)

    {spline(vertices, (count - 1) * @samples_per_span + 1), random}
  end

  @doc false
  @spec loop(point(), {number(), number()}, settings(), :rand.state()) ::
          {[stroke()], :rand.state()}
  def loop(centre, {radius_x, radius_y} = radii, %{passes: passes} = settings, random)
      when radius_x >= 0 and radius_y >= 0 and is_integer(passes) and passes > 0 do
    root_mean_square = :math.sqrt((radius_x * radius_x + radius_y * radius_y) / 2)

    count =
      (:math.pi() * root_mean_square / @loop_spacing)
      |> ceil()
      |> max(@fewest_loop_vertices)
      |> min(@most_loop_vertices)

    reach = @loop_reach * settings.roughness

    Enum.map_reduce(0..(passes - 1)//1, random, fn pass, random ->
      loop_stroke(centre, radii, {count, min(pass, 1) / 2}, reach, random)
    end)
  end

  # One pass's polyline: `count` vertices from one step past the right, `shift` of a step on,
  # each turned and moved, then the second again.
  defp loop_stroke({centre_x, centre_y}, {radius_x, radius_y}, {count, shift}, reach, random) do
    step = 2 * :math.pi() / count

    {[_first, second | _rest] = vertices, random} =
      Enum.map_reduce(1..count, random, fn index, random ->
        {turn, random} = symmetric(step / 2, random)
        {direction, random} = uniform(random)
        {distance, random} = uniform(random)
        angle = (index + shift) * step + turn
        moved = 2 * :math.pi() * direction

        {{centre_x + radius_x * :math.cos(angle) + reach * distance * :math.cos(moved),
          centre_y + radius_y * :math.sin(angle) + reach * distance * :math.sin(moved)}, random}
      end)

    {Enum.concat(vertices, [second]), random}
  end

  # Ramanujan's approximation of an ellipse's circumference, enough to choose a vertex count.
  defp ellipse_circumference(radius_x, radius_y) do
    :math.pi() *
      (3 * (radius_x + radius_y) -
         :math.sqrt((3 * radius_x + radius_y) * (radius_x + 3 * radius_y)))
  end

  @doc false
  # A Catmull-Rom spline through the vertices, `count` points spread along it by each span's
  # chord, its ends the first and last vertices; each end's missing neighbour is its neighbour
  # reflected through it, so the spline leaves and reaches the ends along the first and last
  # chords.
  @spec sample([point()], pos_integer()) :: stroke()
  def sample([first, second | _rest] = vertices, count) when is_integer(count) and count >= 2 do
    [last, before_last | _rest] = Enum.reverse(vertices)
    spline([reflected(second, first) | vertices] ++ [reflected(before_last, last)], count)
  end

  # The spline through all but the first and last vertices, which only steer its ends; with no
  # length along it, each point is the first vertex, where the first span starts.
  defp spline(padded, count) do
    spans = Enum.chunk_every(padded, 4, 1, :discard)
    chords = Enum.map(spans, fn [_before, start, finish, _after] -> distance(start, finish) end)
    total = Enum.sum(chords)

    Enum.map(0..(count - 1)//1, fn index ->
      span_point(spans, chords, total * index / (count - 1))
    end)
  end

  # The point `travelled` points along the chords, in the span it falls in.
  defp span_point([span], [chord], travelled), do: catmull_rom(span, fraction(travelled, chord))

  defp span_point([span | spans], [chord | chords], travelled) do
    if travelled <= chord,
      do: catmull_rom(span, fraction(travelled, chord)),
      else: span_point(spans, chords, travelled - chord)
  end

  defp fraction(_travelled, chord) when chord == 0, do: 0.0
  defp fraction(travelled, chord), do: min(travelled / chord, 1.0)

  defp catmull_rom([{x0, y0}, {x1, y1}, {x2, y2}, {x3, y3}], t) do
    {catmull_rom(x0, x1, x2, x3, t), catmull_rom(y0, y1, y2, y3, t)}
  end

  defp catmull_rom(before, start, finish, beyond, t) do
    0.5 *
      (2 * start + (finish - before) * t +
         (2 * before - 5 * start + 4 * finish - beyond) * t * t +
         (3 * start - before - 3 * finish + beyond) * t * t * t)
  end

  defp reflected({x, y}, {through_x, through_y}), do: {2 * through_x - x, 2 * through_y - y}

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)

  defp on_line({x, y}, {along_x, along_y}, travelled),
    do: {x + along_x * travelled, y + along_y * travelled}

  defp moved({x, y}, {by_x, by_y}), do: {x + by_x, y + by_y}
  defp scaled({x, y}, factor), do: {x * factor, y * factor}
  defp float_point({x, y}), do: {x * 1.0, y * 1.0}

  # A float in [0, 1).
  defp uniform(random), do: :rand.uniform_s(random)

  # A float in [-reach, reach).
  defp symmetric(reach, random) do
    {value, random} = uniform(random)
    {(2 * value - 1) * reach, random}
  end

  # An offset within a disc of the reach, its distance the 0.7th power of a uniform draw, so it
  # gathers toward the centre as ggsketch's ends do: a uniform spread over the disc strays too
  # far too often, a distance uniform along the radius too little.
  defp disc(reach, random) do
    {spread, random} = uniform(random)
    {angle, random} = uniform(random)
    radius = reach * spread ** 0.7

    {{radius * :math.cos(2 * :math.pi() * angle), radius * :math.sin(2 * :math.pi() * angle)},
     random}
  end
end

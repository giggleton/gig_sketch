defmodule GigSketch.Rough do
  @moduledoc false

  # The hand-drawn geometry, in points, y up: a straight line drawn as wobbled strokes, an
  # ellipse drawn as a loop that overruns its start, the line as ggsketch 2.0.0's drawings show
  # it, measured from them (the plan's "Line wander"), the ellipse worked out from Wood et al.,
  # "Sketchy Rendering for Information Visualization" (TVCG 18(12), 2012, §4); never from
  # ggsketch's or rough.js's code.
  #
  # A path's corners, its ends among them, are moved once, each within a disc whose radius is
  # `@reach` points per `roughness` times the square root of a length in inches, its distance
  # uniform along the radius: an end's its segment's length, a corner between two segments the
  # mean of theirs. Each pass is one stroke along all of it, every pass through the same moved
  # corners, so a corner stays a corner. Each segment of a pass is a cubic Bézier from its moved
  # start to its moved end, its two controls a half and three quarters along the segment, each
  # slid along it by up to a twentieth of it, whatever the roughness, then moved by up to the
  # segment's reach across the page and up it, and both moved across the segment by one bow of
  # up to the reach times `bowing`. A segment is sampled evenly in the curve's parameter, 10
  # points an inch of segment rounded up and at least 3, so a roughness of 0 draws every pass
  # straight along the segment. A line is a path of one segment; a ring is a path round its
  # corners and back to the first, moved afresh there, so the loop need not quite close.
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
  # A path's reach in points per roughness times the square root of a length in inches, and its
  # controls' places along a segment and how far they slide either side, as fractions of it.
  @reach 3.6
  @controls [0.5, 0.75]
  @slide 0.05
  @fewest_samples 3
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
      when is_integer(passes) and passes > 0,
      do: path_strokes(points, settings, random)

  @doc false
  # A closed ring through the points, each pass one stroke round it and back to its start, the
  # start moved afresh where the stroke comes back to it, so the loop need not quite close.
  @spec ring([point()], settings(), :rand.state()) :: {[stroke()], :rand.state()}
  def ring([first | _rest] = points, settings, random),
    do: path(points ++ [first], settings, random)

  # Each pass one stroke through the path's corners, moved once for every pass.
  defp path_strokes(points, %{passes: passes} = settings, random) do
    case Enum.dedup(points) do
      [only] ->
        stroke = [float_point(only), float_point(List.last(points))]
        {List.duplicate(stroke, passes), random}

      [_first | rest] = corners ->
        lengths = Enum.zip_with(corners, rest, &distance/2)
        {moved, random} = moved_corners(corners, lengths, settings.roughness, random)

        spans =
          Enum.zip_with([corners, rest, moved, tl(moved), lengths], fn
            [from, to, start, finish, length] -> {from, to, start, finish, length}
          end)

        Enum.map_reduce(1..passes//1, random, fn _pass, random ->
          pass_stroke(spans, settings, random)
        end)
    end
  end

  # One pass: each segment's curve in turn, each after the first without its start, which is the
  # last one's end.
  defp pass_stroke(spans, settings, random) do
    {[first | others], random} =
      Enum.map_reduce(spans, random, fn span, random -> segment(span, settings, random) end)

    {first ++ Enum.flat_map(others, &tl/1), random}
  end

  # Each corner moved within its disc: an end's by its segment's length, a corner between two
  # by the mean of theirs.
  defp moved_corners(corners, lengths, roughness, random) do
    means = Enum.zip_with(lengths, tl(lengths), fn before, beyond -> (before + beyond) / 2 end)
    spans = [hd(lengths)] ++ means ++ [List.last(lengths)]

    Enum.zip_with(corners, spans, fn corner, span -> {corner, span} end)
    |> Enum.map_reduce(random, fn {corner, span}, random ->
      {offset, random} = disc(@reach * scale(span, roughness), random)
      {moved(corner, offset), random}
    end)
  end

  # One segment of a pass: the Bézier from its moved start to its moved end through its two
  # controls, sampled evenly in the curve's parameter.
  defp segment({{from_x, from_y} = from, {to_x, to_y}, start, finish, length}, settings, random) do
    reach = @reach * scale(length, settings.roughness)
    along = {(to_x - from_x) / length, (to_y - from_y) / length}
    across = {-elem(along, 1), elem(along, 0)}

    {controls, random} =
      Enum.map_reduce(@controls, random, fn place, random ->
        {slide, random} = symmetric(@slide, random)
        {jitter_x, random} = symmetric(reach, random)
        {jitter_y, random} = symmetric(reach, random)
        {moved(on_line(from, along, length * (place + slide)), {jitter_x, jitter_y}), random}
      end)

    {bow, random} = symmetric(reach * settings.bowing, random)

    [first_control, second_control] =
      Enum.map(controls, fn control -> moved(control, scaled(across, bow)) end)

    samples = max(@fewest_samples, ceil(length / @points_per_inch * @samples_per_inch))
    {bezier(start, first_control, second_control, finish, samples), random}
  end

  defp bezier({x0, y0}, {x1, y1}, {x2, y2}, {x3, y3}, samples) do
    Enum.map(0..(samples - 1)//1, fn index ->
      t = index / (samples - 1)
      rest = 1 - t
      {a, b, c, d} = {rest ** 3, 3 * t * rest ** 2, 3 * t ** 2 * rest, t ** 3}
      {a * x0 + b * x1 + c * x2 + d * x3, a * y0 + b * y1 + c * y2 + d * y3}
    end)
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

  # A Catmull-Rom spline through all but the first and last vertices, which only steer its ends,
  # `count` points spread along it by each span's chord; with no length along it, each point is
  # the first vertex, where the first span starts.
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

  # An offset within a disc of the reach, its distance uniform along the radius, so it gathers
  # toward the centre as ggsketch's corners do.
  defp disc(reach, random) do
    {spread, random} = uniform(random)
    {angle, random} = uniform(random)
    radius = reach * spread

    {{radius * :math.cos(2 * :math.pi() * angle), radius * :math.sin(2 * :math.pi() * angle)},
     random}
  end
end

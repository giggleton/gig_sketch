defmodule GigSketch.Hachure do
  @moduledoc false

  # The straight lines that fill a shape with hachure, in points from the box's bottom left, y
  # up, before any is drawn rough: the shape turned by minus the angle, crossed by level scan
  # lines on a grid of the gap counted from the box's corner, as ggsketch 2.0.0 places them
  # (`ceiling(lowest / gap) * gap` upward), each scan line's crossings with the shape's edges
  # paired off left to right, so a ring inside another is a hole (`:evenodd`), or, by the
  # `:winding` rule, each run of the line the rings wind round at all, counting an edge running up
  # as one turn and one running down as one back, and each pair turned back by the angle. The
  # method is Shihn's 2020 rough.js post's scan-line fill.
  #
  # Each crossing is where the edge is at that scan line. ggsketch starts an edge's crossing where
  # the edge is lowest, which is a scan line only when it falls on the grid, so its slanted lines
  # end off the outline by up to a gap times the edge's slope; gig_sketch's end on it (the plan's
  # decision S5). The lines and their places are ggsketch's; at a corner where ggsketch's stale
  # crossings meet and drop a line, gig_sketch may keep a short one.
  #
  # `inside?/3` says whether a straight line between two places stays inside the shape, its outline
  # counted inside, which is where a zigzag fill joins its lines; `covers?/3` whether a place is,
  # which is where a stipple keeps its dots; `across/4` where one line through a place at its own
  # angle runs inside, which is where a pencil shade's turned lines are cut.

  @typedoc "A place in points from the box's bottom left, y up."
  @type point :: {float(), float()}

  @typedoc "A closed ring: its corners in order, the last joined back to the first."
  @type ring :: [point()]

  @typedoc "One hachure line, its two ends."
  @type segment :: {point(), point()}

  # ggsketch's default gap: 15% of the shape's smaller side, between 0.04 and 0.4 inches.
  @gap_share 0.15
  @narrowest_gap 0.04 * 72
  @widest_gap 0.4 * 72
  # How near a scan line counts as on an edge's end, and how short a pair is dropped, as ggsketch.
  @tolerance 1.0e-9

  @doc false
  @spec default_gap([ring()]) :: float()
  def default_gap(rings) when is_list(rings) do
    points = Enum.concat(rings)
    {low_x, high_x} = points |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
    {low_y, high_y} = points |> Enum.map(fn {_x, y} -> y end) |> Enum.min_max()
    (@gap_share * min(high_x - low_x, high_y - low_y)) |> max(@narrowest_gap) |> min(@widest_gap)
  end

  @doc false
  @spec lines([ring()], number(), number(), :evenodd | :winding) :: [segment()]
  def lines(rings, gap, degrees, rule \\ :evenodd)
      when is_list(rings) and gap > 0 and is_number(degrees) and rule in [:evenodd, :winding] do
    angle = degrees * :math.pi() / 180

    case turned_edges(rings, angle) do
      [] -> []
      edges -> scan(edges, gap, angle, rule)
    end
  end

  # The runs of the line through a place at an angle that lie inside the shape, found as each of
  # `lines/4`'s lines is.
  @doc false
  @spec across([ring()], point(), number(), :evenodd | :winding) :: [segment()]
  def across(rings, place, degrees, rule)
      when is_list(rings) and is_number(degrees) and rule in [:evenodd, :winding] do
    angle = degrees * :math.pi() / 180
    {_along, level} = turned(place, -angle)
    rings |> turned_edges(angle) |> level_segments(level, angle, rule)
  end

  defp turned_edges(rings, angle) do
    Enum.flat_map(rings, fn ring ->
      ring
      |> Enum.map(fn point -> turned(point, -angle) end)
      |> closed_edges()
    end)
  end

  # Each edge not level, as {lowest y, highest y, x at the lowest, x per unit of y, 1 running up
  # or -1 running down}.
  defp closed_edges([]), do: []

  defp closed_edges([first | _rest] = points) do
    points
    |> Enum.zip_with(tl(points) ++ [first], &edge/2)
    |> Enum.reject(fn edge -> edge == :level end)
  end

  defp edge({_from_x, from_y}, {_to_x, to_y}) when from_y == to_y, do: :level

  defp edge({_from_x, from_y} = from, {_to_x, to_y} = to) do
    {{low_x, low_y}, {high_x, high_y}, turn} =
      if from_y < to_y, do: {from, to, 1}, else: {to, from, -1}

    {low_y, high_y, low_x, (high_x - low_x) / (high_y - low_y), turn}
  end

  defp scan(edges, gap, angle, rule) do
    lowest =
      edges |> Enum.map(fn {low_y, _high_y, _low_x, _slope, _turn} -> low_y end) |> Enum.min()

    highest =
      edges |> Enum.map(fn {_low_y, high_y, _low_x, _slope, _turn} -> high_y end) |> Enum.max()

    first = Float.ceil(lowest / gap) * gap

    first
    |> Stream.iterate(fn level -> level + gap end)
    |> Enum.take_while(fn level -> level < highest end)
    |> Enum.flat_map(fn level -> level_segments(edges, level, angle, rule) end)
  end

  defp level_segments(edges, level, angle, rule) do
    edges
    |> Enum.filter(fn {low_y, high_y, _low_x, _slope, _turn} ->
      low_y <= level + @tolerance and high_y > level + @tolerance
    end)
    |> Enum.map(fn {low_y, _high_y, low_x, slope, turn} ->
      {low_x + slope * (level - low_y), turn}
    end)
    |> Enum.sort()
    |> paired(rule)
    |> Enum.filter(fn [left, right] -> right > left + @tolerance end)
    |> Enum.map(fn [left, right] ->
      {turned({left, level}, angle), turned({right, level}, angle)}
    end)
  end

  # A scan line's crossings, left to right, paired into the runs inside the shape: every other
  # stretch by the even-odd rule; by the winding rule, from where the count of turns leaves 0 to
  # where it comes back.
  defp paired(crossings, :evenodd) do
    crossings
    |> Enum.map(fn {place, _turn} -> place end)
    |> Enum.chunk_every(2, 2, :discard)
  end

  defp paired(crossings, :winding) do
    {runs, _count, _start} =
      Enum.reduce(crossings, {[], 0, nil}, fn {place, turn}, {runs, count, start} ->
        case {count, count + turn} do
          {0, _inside} -> {runs, count + turn, place}
          {_inside, 0} -> {[[start, place] | runs], 0, nil}
          {_inside, next} -> {runs, next, start}
        end
      end)

    Enum.reverse(runs)
  end

  # Whether a straight line between two places stays inside the shape, its outline counted inside:
  # the line cut where it meets any edge, and each piece's middle inside by the rule or on an edge.
  @doc false
  @spec inside?([ring()], segment(), :evenodd | :winding) :: boolean()
  def inside?(rings, {from, to}, rule) when is_list(rings) and rule in [:evenodd, :winding] do
    sides = Enum.flat_map(rings, &sides/1)

    sides
    |> Enum.flat_map(fn side -> meeting(from, to, side) end)
    |> Enum.concat([0.0, 1.0])
    |> Enum.sort()
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.all?(fn [start, finish] ->
      covered?(along(from, to, (start + finish) / 2), sides, rule)
    end)
  end

  # Whether a place is inside the shape by the rule, or on its outline.
  @doc false
  @spec covers?([ring()], point(), :evenodd | :winding) :: boolean()
  def covers?(rings, place, rule) when is_list(rings) and rule in [:evenodd, :winding],
    do: covered?(place, Enum.flat_map(rings, &sides/1), rule)

  defp covered?(place, sides, rule),
    do: Enum.any?(sides, fn side -> on?(place, side) end) or within?(place, sides, rule)

  defp sides([]), do: []
  defp sides([first | _rest] = ring), do: Enum.zip(ring, tl(ring) ++ [first])

  # Where along the line, as a share of it strictly between its ends, it meets a side; none where
  # they run the same way.
  defp meeting({from_x, from_y}, {to_x, to_y}, {{side_x, side_y}, {end_x, end_y}}) do
    {run_x, run_y} = {to_x - from_x, to_y - from_y}
    {side_run_x, side_run_y} = {end_x - side_x, end_y - side_y}
    across = run_x * side_run_y - run_y * side_run_x

    if abs(across) < @tolerance do
      []
    else
      {apart_x, apart_y} = {side_x - from_x, side_y - from_y}
      share = (apart_x * side_run_y - apart_y * side_run_x) / across
      side_share = (apart_x * run_y - apart_y * run_x) / across

      if share > 0 and share < 1 and side_share >= -@tolerance and side_share <= 1 + @tolerance,
        do: [share],
        else: []
    end
  end

  defp along({from_x, from_y}, {to_x, to_y}, share),
    do: {from_x + share * (to_x - from_x), from_y + share * (to_y - from_y)}

  # Whether a place lies on a side, within a millionth of a point.
  defp on?({x, y}, {{side_x, side_y}, {end_x, end_y}}) do
    {run_x, run_y} = {end_x - side_x, end_y - side_y}
    length = run_x * run_x + run_y * run_y

    share =
      if length == 0, do: 0.0, else: ((x - side_x) * run_x + (y - side_y) * run_y) / length

    {near_x, near_y} = along({side_x, side_y}, {end_x, end_y}, share |> max(0.0) |> min(1.0))
    (x - near_x) ** 2 + (y - near_y) ** 2 <= 1.0e-12
  end

  # Whether a place is inside by the rule: the sides crossing a line from it to the right, counted
  # (`:evenodd`, inside when odd) or counted by the way they run (`:winding`, inside unless 0).
  defp within?({x, y}, sides, rule) do
    turns =
      sides
      |> Enum.filter(fn {{side_x, side_y}, {end_x, end_y}} ->
        side_y <= y != end_y <= y and
          side_x + (y - side_y) * (end_x - side_x) / (end_y - side_y) > x
      end)
      |> Enum.map(fn {{_side_x, side_y}, {_end_x, end_y}} ->
        if end_y > side_y, do: 1, else: -1
      end)

    case rule do
      :evenodd -> rem(length(turns), 2) == 1
      :winding -> Enum.sum(turns) != 0
    end
  end

  defp turned({x, y}, angle) do
    {:math.cos(angle) * x - :math.sin(angle) * y, :math.sin(angle) * x + :math.cos(angle) * y}
  end
end

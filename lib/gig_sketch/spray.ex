defmodule GigSketch.Spray do
  @moduledoc false

  # A stroke sprayed, as ggsketch 2.0.0's `"spray"` medium draws one, measured from its drawings over
  # 25 seeds (the plan's "Group 4"), every distance but the dots' spacing in widths of the line:
  #
  #   * `@dots_per_inch` dots to each inch of the stroke, rounded, and at least one, each at a place
  #     drawn evenly along its length, then moved straight across it, never past its ends, by a
  #     normal distance of standard deviation `@spread`;
  #   * a dot's radius falls with its distance from the stroke, from `@far + @near` on it down to
  #     `@far`, as the normal curve of the same spread does, then is up to half as small or as large
  #     again, evenly;
  #   * a stroke of no length is a round puff of `@puff_dots` dots to each point of the line's width,
  #     each moved a normal distance of the same spread any way, its radius as above but no
  #     smaller or larger.
  #
  # The dots are filled in the line's colour, each as opaque as the medium.

  alias Giggly.Drawing.Circle
  alias GigSketch.Rough

  @dots_per_inch 220
  @points_per_inch 72
  @spread 1.8
  @near 0.33
  @far 0.22
  @puff_dots 33

  @doc false
  @spec draw([Rough.point()], map(), number(), :rand.state()) :: {[Circle.t()], :rand.state()}
  def draw([{x, y}], line, opacity, random) do
    count = max(round(@puff_dots * line.stroke_width), 1)

    Enum.map_reduce(1..count, random, fn _dot, random ->
      {turn, random} = :rand.uniform_s(random)
      {away, random} = away(random)
      angle = 2 * :math.pi() * turn
      reach = away * line.stroke_width
      place = {x + reach * :math.cos(angle), y + reach * :math.sin(angle)}
      {dot(place, radius(away), line, opacity), random}
    end)
  end

  def draw([_first | rest] = stroke, line, opacity, random) do
    {runs, total} =
      stroke
      |> Enum.zip_with(rest, fn from, to -> {from, to} end)
      |> Enum.map_reduce(0.0, &run/2)

    count = max(round(total / @points_per_inch * @dots_per_inch), 1)

    {places, random} =
      Enum.map_reduce(1..count, random, fn _dot, random ->
        {share, random} = :rand.uniform_s(random)
        {share * total, random}
      end)

    places
    |> Enum.sort()
    |> on_runs(runs)
    |> Enum.map_reduce(random, fn {{x, y}, {along_x, along_y}}, random ->
      {away, random} = away(random)
      {size, random} = :rand.uniform_s(random)
      across = away * line.stroke_width
      place = {x - along_y * across, y + along_x * across}
      {dot(place, radius(away) * (0.5 + size), line, opacity), random}
    end)
  end

  # How far from the stroke a dot is, either side, in widths of the line.
  defp away(random) do
    {away, random} = :rand.normal_s(random)
    {away * @spread, random}
  end

  defp radius(away), do: @far + @near * :math.exp(-(away ** 2) / (2 * @spread ** 2))

  # One straight run of the stroke: where it starts, its direction, and how far along the stroke it
  # starts and ends.
  defp run({{from_x, from_y}, {to_x, to_y}}, start) do
    length = :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)
    along = {(to_x - from_x) / length, (to_y - from_y) / length}
    {{{from_x, from_y}, along, start, start + length}, start + length}
  end

  # The place on the runs, and its run's direction, at each distance along them, nearest first.
  defp on_runs(distances, runs) do
    {places, _runs} =
      Enum.map_reduce(distances, runs, fn distance, runs ->
        [{{x, y}, {along_x, along_y}, start, _finish} | _rest] = runs = from_run(runs, distance)
        along = distance - start
        {{{x + along_x * along, y + along_y * along}, {along_x, along_y}}, runs}
      end)

    places
  end

  # The runs from the one `distance` falls on.
  defp from_run([{_from, _along, _start, finish} | [_next | _] = rest], distance)
       when distance > finish,
       do: from_run(rest, distance)

  defp from_run(runs, _distance), do: runs

  defp dot({x, y}, radius, line, opacity) do
    %Circle{
      x: x,
      y: y,
      radius: radius * line.stroke_width,
      fill: line.color,
      fill_opacity: opacity,
      color: :none
    }
  end
end

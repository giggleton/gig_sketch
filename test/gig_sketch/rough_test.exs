defmodule GigSketch.RoughTest do
  use ExUnit.Case, async: true

  import GigSketchTest.Snapshot

  alias GigSketch.Rough

  @inch 72.0
  @settings %{roughness: 1, bowing: 1, passes: 2}

  describe "line/4" do
    test "draws the same strokes from the same random state, and others from another seed" do
      draw = fn seed ->
        Rough.line({0.0, 0.0}, {@inch, 0.0}, @settings, Rough.random(seed, :line))
      end

      {strokes, _random} = draw.(1)
      assert {^strokes, _random} = draw.(1)
      refute elem(draw.(2), 0) == strokes
    end

    test "hands back the state after its draws, so the next line draws afresh" do
      {first, random} = Rough.line({0.0, 0.0}, {@inch, 0.0}, @settings, Rough.random(1, :line))
      {second, _random} = Rough.line({0.0, 0.0}, {@inch, 0.0}, @settings, random)

      refute first == second
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), wander/probe1.R and probe3.R: at roughness 0
    # every stroke lies on the line whatever the bowing, from end to end, 10 points an inch; its
    # points crowd toward its end, as a curve's whose controls lie half and three quarters along,
    # each slid along with the seed, so two passes' points differ.
    test "at roughness 0 draws each pass straight from end to end, whatever the bowing" do
      settings = %{roughness: 0, bowing: 4, passes: 2}

      {[first, second] = strokes, _random} =
        Rough.line({0.0, 0.0}, {3 * @inch, 0.0}, settings, Rough.random(1, :line))

      for [start, next | _rest] = stroke <- strokes do
        assert length(stroke) == 30
        assert start == {0.0, 0.0}
        assert_in_delta elem(List.last(stroke), 0), 3 * @inch, 1.0e-9
        assert Enum.all?(stroke, fn {_x, y} -> y == 0 end)

        [last, before_last | _rest] = Enum.reverse(stroke)
        assert elem(next, 0) - elem(start, 0) > elem(last, 0) - elem(before_last, 0)
      end

      refute first == second
    end

    test "draws a line of no length as its one point, twice" do
      {strokes, _random} = Rough.line({5, 6}, {5, 6}, @settings, Rough.random(1, :line))
      assert strokes == [[{5.0, 6.0}, {5.0, 6.0}], [{5.0, 6.0}, {5.0, 6.0}]]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), wander/probe1.R and probe5.R: a stroke has
    # 10 points an inch of line, rounded up, and at least 3.
    test "samples 10 points an inch of line, rounded up, and at least 3" do
      settings = %{roughness: 0, bowing: 1, passes: 1}

      for {inches, count} <- [{0.02, 3}, {0.31, 4}, {1.0, 10}, {3.137, 32}] do
        {[stroke], _random} =
          Rough.line({0.0, 0.0}, {inches * @inch, 0.0}, settings, Rough.random(1, :line))

        assert {inches, length(stroke)} == {inches, count}
      end
    end

    test "draws a slanted line along its slant" do
      settings = %{roughness: 0, bowing: 1, passes: 1}
      {[stroke], _random} = Rough.line({1.0, 2.0}, {73.0, 74.0}, settings, Rough.random(1, :line))

      assert length(stroke) == 15
      assert Enum.all?(stroke, fn {x, y} -> abs(y - x - 1) < 1.0e-9 end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), wander/probe1.R and probe7.R (prof.py),
    # roughness 1, bowing 0: a stroke strays from its line a mean of 0.92 pt over the middle fifth
    # of a 1 in line, 1.61 pt of a 3 in one and 2.29 pt of a 6 in one, in proportion to the
    # square root of the length, and 1.76 pt over the first tenth of the 3 in one: as far along
    # all of it, not pinned near its middle. Ours are matched by band.
    test "strays as far as ggsketch's strokes along all of the line, as the root of its length" do
      for {inches, golden} <- [{1, 0.92}, {3, 1.61}, {6, 2.29}] do
        assert_in_delta wander(inches * @inch, 0, {0.4, 0.6}), golden, golden * 0.12
      end

      assert_in_delta wander(3 * @inch, 0, {-1, 0.1}), 1.76, 1.76 * 0.12
    end

    # Golden: ggsketch 2.0.0, wander/probe1.R: at bowing 1 a 3 in stroke strays a mean of 2.50 pt
    # over 0.5 to 0.7 along it, where its bow is largest.
    test "bows further with more bowing" do
      assert_in_delta wander(3 * @inch, 1, {0.5, 0.7}), 2.5, 2.5 * 0.12
    end

    # Golden: ggsketch 2.0.0, wander/probe3.R and probe4.R (segs.py): every pass starts and ends on
    # the same moved ends, which stray at most 3.6 pt × the square root of the length in inches
    # (7.17 pt over 200 seeds at a path's end on a 4 in segment).
    test "moves its ends once for every pass, within 3.6 pt times the root of the length" do
      {strokes, _random} =
        Enum.map_reduce(1..400, Rough.random(1, :ends), fn _line, random ->
          Rough.line({0.0, 0.0}, {4 * @inch, 0.0}, @settings, random)
        end)

      for [first, second] <- strokes do
        assert hd(first) == hd(second)
        assert List.last(first) == List.last(second)
      end

      farthest =
        strokes
        |> Enum.map(fn [stroke, _second] -> distance(hd(stroke), {0.0, 0.0}) end)
        |> Enum.max()

      assert farthest <= 3.6 * 2 and farthest > 0.95 * 3.6 * 2
    end
  end

  describe "path/3" do
    test "refuses no passes" do
      random = Rough.random(1, :path)

      assert_raise FunctionClauseError, fn ->
        Rough.path([{0.0, 0.0}, {72.0, 0.0}], %{@settings | passes: 0}, random)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), wander/probe4.R (200 seeds): where a 4 in
    # segment meets a 0.56 in one, the corner strays at most 5.40 and 5.43 pt, 3.6 pt × the square
    # root of the two segments' mean length; the shorter's reach, 2.69 pt, or the longer's,
    # 7.20 pt, is each far off. The corner is the 40th point, the first segment's last.
    test "moves a corner as far as the root of its two segments' mean length allows" do
      corners = [{0.0, 0.0}, {4 * @inch, 0.0}, {4.25 * @inch, 0.5 * @inch}, {8.25 * @inch, 36.0}]
      settings = %{roughness: 1, bowing: 0, passes: 1}

      {paths, _random} =
        Enum.flat_map_reduce(1..400, Rough.random(1, :corner), fn _path, random ->
          Rough.path(corners, settings, random)
        end)

      reach = 3.6 * :math.sqrt((4 + :math.sqrt(0.25 ** 2 + 0.5 ** 2)) / 2)

      farthest =
        paths
        |> Enum.map(fn path -> path |> Enum.at(39) |> distance({4 * @inch, 0.0}) end)
        |> Enum.max()

      assert length(hd(paths)) == 84
      assert farthest <= reach and farthest > 0.95 * reach
    end
  end

  describe "ring/3" do
    @triangle [{0.0, 0.0}, {144.0, 0.0}, {72.0, 144.0}]

    test "at roughness 0 runs round its corners and back to the first" do
      settings = %{roughness: 0, bowing: 1, passes: 2}
      {strokes, _random} = Rough.ring(@triangle, settings, Rough.random(1, :ring))

      for stroke <- strokes do
        assert hd(stroke) == {0.0, 0.0}
        {last_x, last_y} = List.last(stroke)
        assert_in_delta last_x, 0, 1.0e-9
        assert_in_delta last_y, 0, 1.0e-9
      end
    end

    test "leaves a rough loop open where it comes back to its start" do
      {[stroke | _rest], _random} = Rough.ring(@triangle, @settings, Rough.random(1, :ring))
      refute hd(stroke) == List.last(stroke)
    end
  end

  describe "ellipse/4" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe7.R (points.py): a point at roughness
    # 0 is a circle whose stroke turns 363° to 426°, so it overruns its start.
    test "at roughness 0 runs round the ellipse and past its start" do
      settings = %{roughness: 0, bowing: 1, passes: 2}

      {strokes, _random} =
        Enum.flat_map_reduce(1..20, Rough.random(1, :ellipse), fn _point, random ->
          Rough.ellipse({10.0, 20.0}, {28.0, 14.0}, settings, random)
        end)

      for stroke <- strokes do
        assert Enum.all?(stroke, fn {x, y} ->
                 abs(((x - 10) / 28) ** 2 + ((y - 20) / 14) ** 2 - 1) < 0.05
               end)

        turn = turned(stroke, {10.0, 20.0}, {28.0, 14.0})
        assert turn > 360 - 1.0e-6 and turn < 432 + 1.0e-6
      end
    end

    # Golden: ggsketch 2.0.0, probe7.R: at roughness 1 a point's radius strays a median of 2.0 pt
    # from its median, at size 20 and at size 5 alike.
    test "strays from its radius as far as ggsketch's points, whatever their size" do
      assert_in_delta radial_spread(28.4), 2.0, 2.0 * 0.15
      assert_in_delta radial_spread(7.1), 2.0, 2.0 * 0.15
    end
  end

  describe "loop/4" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe1.R, golden.R and probe3.R: at
    # roughness 0 a circle's or an ellipse's loop lies on it, its vertices as many as half a
    # circle of its root-mean-square radius holds 0.1 in apart, at least 10 and at most 200, and
    # it ends on its second vertex. Moved by the spacing, the limits or the radius counted from.
    test "at roughness 0 lies on the ellipse, as many vertices as ggsketch's, ending on its second" do
      settings = %{roughness: 0, bowing: 1, passes: 2}

      for {radii, count} <- [
            {{144.0, 144.0}, 63},
            {{187.261, 70.081}, 62},
            {{3.0, 2.0}, 10},
            {{5000.0, 5000.0}, 200}
          ] do
        {strokes, _random} = Rough.loop({10.0, 20.0}, radii, settings, Rough.random(1, :loop))
        {radius_x, radius_y} = radii

        assert length(strokes) == 2

        for [_first, second | _rest] = stroke <- strokes do
          assert {radii, length(stroke)} == {radii, count + 1}
          assert List.last(stroke) == second

          assert Enum.all?(stroke, fn {x, y} ->
                   abs(((x - 10) / radius_x) ** 2 + ((y - 20) / radius_y) ** 2 - 1) < 1.0e-9
                 end)
        end
      end
    end

    # Golden: ggsketch 2.0.0, probe4.R's three passes at roughness 0 over 30 seeds: the first
    # vertex of the first pass a mean of 1.12 steps round, of the second 1.56 and of the third
    # 1.53, every pass after the first half a step on.
    test "starts every pass after the first half a step on" do
      settings = %{roughness: 0, bowing: 1, passes: 3}

      {loops, _random} =
        Enum.map_reduce(1..300, Rough.random(1, :offset), fn _loop, random ->
          Rough.loop({0.0, 0.0}, {144.0, 144.0}, settings, random)
        end)

      step = 2 * :math.pi() / 63

      means =
        loops
        |> Enum.zip()
        |> Enum.map(fn passes ->
          firsts =
            passes
            |> Tuple.to_list()
            |> Enum.map(fn [{x, y} | _rest] -> :math.atan2(y, x) / step end)

          Enum.sum(firsts) / length(firsts)
        end)

      Enum.zip_with(means, [1.0, 1.5, 1.5], fn mean, expected ->
        assert_in_delta mean, expected, 0.1
      end)
    end

    test "draws a flat loop for a radius of 0, and refuses a negative radius or no passes" do
      random = Rough.random(1, :loop)

      for radii <- [{0.0, 0.5}, {0.5, 0.0}] do
        assert {[_first, _second], _random} = Rough.loop({0.0, 0.0}, radii, @settings, random)
      end

      for {radii, passes} <- [{{-0.5, 5.0}, 2}, {{5.0, -0.5}, 2}, {{5.0, 5.0}, 0}] do
        assert_raise FunctionClauseError, fn ->
          Rough.loop({0.0, 0.0}, radii, %{@settings | passes: passes}, random)
        end
      end
    end

    # Golden: ggsketch 2.0.0, probe1.R's circles 4 in across: at roughness 1 a loop's vertices
    # stray a median of 1.99 pt from their median distance from the middle, at roughness 2 3.87 pt.
    test "strays from its radius as far as ggsketch's loops" do
      assert_in_delta loop_spread(1), 1.99, 1.99 * 0.15
      assert_in_delta loop_spread(2), 3.87, 3.87 * 0.15
    end
  end

  # The tests above match the strokes' reach to ggsketch's by band; these pin each calibration and
  # the arithmetic it runs through, every stroke drawn from one seed. Golden: gig_sketch's own
  # strokes, `test/snapshots/rough_*.term`, moved only by a change made on purpose to a reach, a
  # sample count, the curve or the random draws' order, and rewritten then (`GigSketchTest.Snapshot`).
  describe "the strokes drawn from a seed" do
    test "along a slanted line" do
      assert_snapshot(
        "rough_line",
        strokes(Rough.line({10.0, 20.0}, {154.0, 56.0}, @settings, Rough.random(7, :snapshot)))
      )
    end

    test "along a path with a repeated corner and a segment too short to sample" do
      points = [{0.0, 0.0}, {144.0, 0.0}, {144.0, 0.0}, {149.0, 3.0}, {60.0, 100.0}]
      settings = %{roughness: 1.5, bowing: 0.5, passes: 2}

      assert_snapshot(
        "rough_path",
        strokes(Rough.path(points, settings, Rough.random(7, :snapshot)))
      )
    end

    test "round a ring" do
      assert_snapshot(
        "rough_ring",
        strokes(Rough.ring(@triangle, @settings, Rough.random(7, :snapshot)))
      )
    end

    test "round ellipses, wide, round, large and too small for more than the fewest vertices" do
      drawn =
        Enum.map_reduce(
          [
            {{10.0, 20.0}, {28.0, 14.0}},
            {{0.0, 0.0}, {10.0, 10.0}},
            {{50.0, 50.0}, {100.0, 60.0}},
            {{5.0, 5.0}, {2.0, 2.0}}
          ],
          Rough.random(7, :snapshot),
          fn {centre, radii}, random -> Rough.ellipse(centre, radii, @settings, random) end
        )

      assert_snapshot("rough_ellipse", strokes(drawn))
    end

    test "round loops, wide, round, and too small or large for more than the fewest or most" do
      drawn =
        Enum.map_reduce(
          [
            {{10.0, 20.0}, {28.0, 14.0}},
            {{50.0, 50.0}, {100.0, 60.0}},
            {{5.0, 5.0}, {2.0, 2.0}},
            {{0.0, 0.0}, {5000.0, 4000.0}}
          ],
          Rough.random(7, :snapshot),
          fn {centre, radii}, random -> Rough.loop(centre, radii, @settings, random) end
        )

      assert_snapshot("rough_loop", strokes(drawn))
    end
  end

  # The strokes a draw returns, without the random state it hands on.
  defp strokes({strokes, _random}), do: strokes

  # The mean distance from a level line of many strokes' points between two shares of its length.
  defp wander(length, bowing, {from, to}) do
    {strokes, _random} =
      Enum.flat_map_reduce(1..400, Rough.random(1, :band), fn _line, random ->
        Rough.line({0.0, 0.0}, {length, 0.0}, %{@settings | bowing: bowing}, random)
      end)

    distances =
      for {x, y} <- Enum.concat(strokes), x >= from * length, x < to * length, do: abs(y)

    Enum.sum(distances) / length(distances)
  end

  defp distance({x, y}, {other_x, other_y}),
    do: :math.sqrt((x - other_x) ** 2 + (y - other_y) ** 2)

  # The median over many circles' points of their distance from the median radius.
  defp radial_spread(radius) do
    {strokes, _random} =
      Enum.flat_map_reduce(1..400, Rough.random(1, :spread), fn _point, random ->
        Rough.ellipse({0.0, 0.0}, {radius, radius}, @settings, random)
      end)

    radii = strokes |> Enum.concat() |> Enum.map(fn {x, y} -> :math.sqrt(x * x + y * y) end)
    middle = median(radii)
    radii |> Enum.map(fn distance -> abs(distance - middle) end) |> median()
  end

  # The median over many loops 4 in across of their vertices' distance from their median radius.
  defp loop_spread(roughness) do
    {strokes, _random} =
      Enum.flat_map_reduce(1..400, Rough.random(1, :spread), fn _loop, random ->
        Rough.loop({0.0, 0.0}, {144.0, 144.0}, %{@settings | roughness: roughness}, random)
      end)

    radii = strokes |> Enum.concat() |> Enum.map(fn {x, y} -> :math.sqrt(x * x + y * y) end)
    middle = median(radii)
    radii |> Enum.map(fn distance -> abs(distance - middle) end) |> median()
  end

  # How far round its ellipse a stroke turns, in degrees of the ellipse's own angle.
  defp turned(stroke, {centre_x, centre_y}, {radius_x, radius_y}) do
    stroke
    |> Enum.map(fn {x, y} ->
      :math.atan2((y - centre_y) / radius_y, (x - centre_x) / radius_x)
    end)
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [from, to] ->
      :math.fmod(to - from + 3 * :math.pi(), 2 * :math.pi()) - :math.pi()
    end)
    |> Enum.sum()
    |> abs()
    |> Kernel.*(180 / :math.pi())
  end

  defp median(values), do: values |> Enum.sort() |> Enum.at(div(length(values), 2))
end

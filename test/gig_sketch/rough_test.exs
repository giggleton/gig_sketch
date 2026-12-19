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

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe6.R: at roughness 0 every stroke lies
    # on the line whatever the bowing, two strokes of 10 points an inch.
    test "at roughness 0 draws each pass straight from end to end, whatever the bowing" do
      settings = %{roughness: 0, bowing: 4, passes: 2}

      {strokes, _random} =
        Rough.line({0.0, 0.0}, {3 * @inch, 0.0}, settings, Rough.random(1, :line))

      assert length(strokes) == 2

      for stroke <- strokes do
        assert length(stroke) == 30
        assert hd(stroke) == {0.0, 0.0}
        assert_in_delta elem(List.last(stroke), 0), 3 * @inch, 1.0e-9
        assert Enum.all?(stroke, fn {_x, y} -> y == 0 end)
      end
    end

    test "draws a line of no length as its one point, twice" do
      {strokes, _random} = Rough.line({5, 6}, {5, 6}, @settings, Rough.random(1, :line))
      assert strokes == [[{5.0, 6.0}, {5.0, 6.0}], [{5.0, 6.0}, {5.0, 6.0}]]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe5.R and probe6.R (wobble.py), level
    # lines at roughness 1: a stroke's largest distance from a 1 in line is a median of 2.12 pt at
    # bowing 1, an end's at most 3.21 pt; at 4 in, each doubles. Ours are matched by band.
    test "strays as far as ggsketch's strokes, in proportion to the square root of the length" do
      assert_in_delta median_deviation(@inch), 2.12, 2.12 * 0.15
      assert_in_delta median_deviation(4 * @inch), 2 * 2.12, 2 * 2.12 * 0.15
      assert farthest_end(@inch) <= 3.3
      assert farthest_end(@inch) > 3.0
    end

    # Golden: ggsketch 2.0.0, probe6.R: at bowing 2 the median is 3.67 pt, at 0 1.65 pt.
    test "bows further with more bowing" do
      assert_in_delta median_deviation(@inch, 2), 3.67, 3.67 * 0.15
      assert_in_delta median_deviation(@inch, 0), 1.65, 1.65 * 0.15
    end

    test "strays along a slanted line as along a level one" do
      settings = %{roughness: 0, bowing: 1, passes: 1}
      {[stroke], _random} = Rough.line({1.0, 2.0}, {73.0, 74.0}, settings, Rough.random(1, :line))

      assert length(stroke) == round(:math.sqrt(2) * 10)
      assert Enum.all?(stroke, fn {x, y} -> abs(y - x - 1) < 1.0e-9 end)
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

  describe "sample/2" do
    test "starts and ends on the first and last vertices, with the points asked for" do
      points = Rough.sample([{0, 0}, {10, 5}, {20, -5}, {30, 0}], 12)

      assert length(points) == 12
      assert hd(points) == {0.0, 0.0}
      assert_in_delta elem(List.last(points), 0), 30, 1.0e-9
      assert_in_delta elem(List.last(points), 1), 0, 1.0e-9
    end

    test "runs straight through vertices on a line" do
      points = Rough.sample([{0, 0}, {10, 10}, {40, 40}], 7)
      assert Enum.all?(points, fn {x, y} -> abs(x - y) < 1.0e-9 end)
    end

    test "repeats the one place of vertices all in one place" do
      assert Rough.sample([{3, 4}, {3, 4}], 3) == [{3.0, 4.0}, {3.0, 4.0}, {3.0, 4.0}]
    end
  end

  # The tests above match the strokes' reach to ggsketch's by band; these pin each calibration and
  # the arithmetic it runs through, every stroke drawn from one seed. Golden: gig_sketch's own
  # strokes, `test/snapshots/rough_*.term`, moved only by a change made on purpose to a reach, a
  # vertex count, the spline or the random draws' order, and rewritten then (`GigSketchTest.Snapshot`).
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

    test "along splines, through repeated vertices and round a bend" do
      assert_snapshot("rough_sample", [
        Rough.sample([{0, 0}, {0, 0}, {10, 5}, {30, -5}, {30, -5}], 9),
        Rough.sample([{0, 0}, {50, 10}, {20, 40}], 15)
      ])
    end
  end

  # The strokes a draw returns, without the random state it hands on.
  defp strokes({strokes, _random}), do: strokes

  # The median over many level lines' strokes of each stroke's largest distance from its line.
  defp median_deviation(length, bowing \\ 1) do
    length
    |> level_strokes(%{@settings | bowing: bowing})
    |> Enum.map(fn stroke -> stroke |> Enum.map(fn {_x, y} -> abs(y) end) |> Enum.max() end)
    |> median()
  end

  defp farthest_end(length) do
    length
    |> level_strokes(@settings)
    |> Enum.flat_map(fn stroke -> [hd(stroke), List.last(stroke)] end)
    |> Enum.map(fn {_x, y} -> abs(y) end)
    |> Enum.max()
  end

  defp level_strokes(length, settings) do
    {strokes, _random} =
      Enum.flat_map_reduce(1..400, Rough.random(1, :band), fn _line, random ->
        Rough.line({0.0, 0.0}, {length, 0.0}, settings, random)
      end)

    strokes
  end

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

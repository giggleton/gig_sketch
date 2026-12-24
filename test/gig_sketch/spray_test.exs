defmodule GigSketch.SprayTest do
  use ExUnit.Case, async: true

  import GigSketchTest.Snapshot

  alias Giggly.Drawing.{Circle, Line}
  alias Giggly.Geom.Mark
  alias GigSketch.Sketch

  # Lines sprayed (`medium: :spray`). Goldens are ggsketch 2.0.0's (ggplot2 4.0.3, R 4.6.1), spray.R
  # and spray2.R, measured from its drawings over 25 seeds, in widths of the line; only a new
  # ggsketch moves them.

  @line %Line{
    points: [{0.0, 0.0}, {576.0, 0.0}],
    color: "#123456",
    opacity: 1.0,
    stroke_width: 1.0
  }

  defp spray(line, sketch \\ []) do
    sketch = struct!(%Sketch{medium: :spray, roughness: 0}, sketch)
    Sketch.restyle(sketch, [line], {720.0, 576.0})
  end

  defp mean(values), do: Enum.sum(values) / length(values)
  defp spread(values), do: :math.sqrt(mean(Enum.map(values, fn value -> value ** 2 end)))

  describe "a level line" do
    # Golden: 1760 dots along 8 in, 220 an inch, each 0.2025 opaque.
    test "is dots in its colour, without outlines" do
      dots = spray(@line)
      assert length(dots) == 1760

      for dot <- dots do
        assert %Circle{fill: "#123456", color: :none} = dot
        assert_in_delta dot.fill_opacity, 0.2025, 1.0e-9
      end
    end

    # Golden: lines 0.02, 0.1 and 0.5 in long are 4, 22 and 110 dots; 0.006, 0.007 and 0.001 in long,
    # 1.32, 1.54 and 0.22 dots' worth, are 1, 2 and 1.
    test "has as many dots as its length asks for, rounded, and at least one" do
      for {inches, count} <- [
            {0.02, 4},
            {0.1, 22},
            {0.5, 110},
            {0.006, 1},
            {0.007, 2},
            {0.001, 1}
          ] do
        assert length(spray(%{@line | points: [{0.0, 0.0}, {72 * inches, 0.0}]})) == count
      end
    end

    # Golden: none is past an end, and a tenth of them lies in each tenth of the line, within 5%.
    test "has its dots evenly along it, and none past its ends" do
      places = for seed <- 1..12, dot <- spray(@line, seed: seed), do: dot.x / 576
      assert Enum.min(places) >= 0 and Enum.max(places) <= 1

      tenths = Enum.frequencies_by(places, fn place -> min(trunc(place * 10), 9) end)
      for {_tenth, count} <- tenths, do: assert_in_delta(count, 2112, 150)
      assert map_size(tenths) == 10
    end

    # Golden: a standard deviation of 1.79 widths across it, as many either side.
    test "scatters its dots across it" do
      across = for seed <- 1..25, dot <- spray(@line, seed: seed), do: dot.y
      assert_in_delta spread(across), 1.79, 0.03
      assert_in_delta mean(across), 0.0, 0.03
    end

    # Golden: the least, mean and greatest radius within 0.2 of the line, about 2.5 from it and about
    # 4.1 from it.
    test "has its largest dots on it and smaller ones farther off" do
      dots = for seed <- 1..25, dot <- spray(@line, seed: seed), do: {abs(dot.y), dot.radius}

      for {from, to, least, middle, most} <- [
            {0.0, 0.2, 0.274, 0.552, 0.825},
            {2.4, 2.6, 0.170, 0.350, 0.531},
            {4.0, 4.2, 0.121, 0.242, 0.367}
          ] do
        radii = for {away, radius} <- dots, away >= from and away < to, do: radius
        assert_in_delta Enum.min(radii), least, 0.01
        assert_in_delta mean(radii), middle, 0.02
        assert_in_delta Enum.max(radii), most, 0.015
      end
    end

    # Golden: at linewidths 0.5 to 10 the dots, no more of them, spread and grow with the line.
    test "has as many dots three times as wide, three times as large and as far off" do
      # From one random state, as a sketch's own is seeded by the line it draws.
      [thin, thick] =
        for width <- [1.0, 3.0] do
          line = %{@line | stroke_width: width}
          random = GigSketch.Rough.random(1, 0)

          {dots, _random} =
            GigSketch.Medium.draw(:spray, line, line.points, %Sketch{roughness: 0}, random)

          dots
        end

      assert length(thin) == length(thick)

      for {one, three} <- Enum.zip(thin, thick) do
        assert_in_delta three.x, one.x, 1.0e-9
        assert_in_delta three.y, 3 * one.y, 1.0e-9
        assert_in_delta three.radius, 3 * one.radius, 1.0e-9
      end
    end

    test "is half as opaque at an opacity of a half" do
      for dot <- spray(%{@line | opacity: 0.5}),
          do: assert_in_delta(dot.fill_opacity, 0.10125, 1.0e-9)
    end
  end

  test "a sloping line's dots are moved straight across it, not past its ends" do
    dots = spray(%{@line | points: [{0.0, 0.0}, {300.0, 400.0}]})
    along = Enum.map(dots, fn dot -> 0.6 * dot.x + 0.8 * dot.y end)
    across = Enum.map(dots, fn dot -> 0.6 * dot.y - 0.8 * dot.x end)

    assert Enum.min(along) > -1.0e-9 and Enum.max(along) < 500 + 1.0e-9
    assert_in_delta spread(across), 1.8, 0.1
  end

  # Golden: a line of 0.1 in then 7.9 in has 23 of its 1760 dots on its first run, the length's share.
  test "a line's runs have dots by their lengths, each across its own run" do
    dots = spray(%{@line | points: [{0.0, 0.0}, {72.0, 0.0}, {72.0, 216.0}, {504.0, 216.0}]})
    assert length(dots) == 2200

    {first, rest} = Enum.split_with(dots, fn dot -> dot.y < 20 and dot.x < 60 end)
    {second, _corners} = Enum.split_with(rest, fn dot -> dot.y > 20 and dot.y < 196 end)
    {last, _corners} = Enum.split_with(rest, fn dot -> dot.x > 92 end)

    # 60 of the first run's 72 points, 176 of the second's 216 and 412 of the last's 432.
    for {run, points} <- [{first, 60}, {second, 176}, {last, 412}],
        do: assert_in_delta(length(run), points * 220 / 72, 60)

    assert_in_delta spread(Enum.map(first, fn dot -> dot.y end)), 1.8, 0.3
    assert_in_delta spread(Enum.map(second, fn dot -> dot.x - 72 end)), 1.8, 0.2
    assert_in_delta spread(Enum.map(last, fn dot -> dot.y - 216 end)), 1.8, 0.2
  end

  describe "a line of no length" do
    # Golden: at a linewidth of 10, 21.34 points, 704 dots.
    test "is a round puff, 33 dots to a point of its width and at least one" do
      place = {30.0, 40.0}

      for {width, count} <- [{21.34, 704}, {1.0, 33}, {0.01, 1}] do
        line = %{@line | points: [place, place], stroke_width: width}
        assert length(spray(line)) == count
        assert length(spray(line, roughness: 2)) == count
      end
    end

    # Golden: half its dots within 1.23 widths of the place, 1.29 either way; radii 0.542 to 0.55
    # within 0.4 of it, 0.319 to 0.356 from 2.4 to 2.8.
    test "has its dots any way round, their size falling with their distance and no more" do
      line = %{@line | points: [{30.0, 40.0}, {30.0, 40.0}], stroke_width: 20.0}

      dots =
        for seed <- 1..25, dot <- spray(line, seed: seed) do
          {right, down} = {(dot.x - 30) / 20, (dot.y - 40) / 20}
          {right, down, :math.sqrt(right ** 2 + down ** 2), dot.radius / 20}
        end

      assert_in_delta spread(Enum.map(dots, fn {right, _, _, _} -> right end)), 1.29, 0.05
      assert_in_delta spread(Enum.map(dots, fn {_, down, _, _} -> down end)), 1.29, 0.05

      for side <- [-1, 1], other <- [-1, 1] do
        quarter =
          Enum.count(dots, fn {right, down, _, _} -> right * side > 0 and down * other > 0 end)

        assert_in_delta quarter / length(dots), 0.25, 0.02
      end

      reaches = dots |> Enum.map(fn {_, _, reach, _} -> reach end) |> Enum.sort()
      assert_in_delta Enum.at(reaches, div(length(reaches), 2)), 1.23, 0.05

      for {from, to, least, most} <- [{0.0, 0.4, 0.542, 0.55}, {2.4, 2.8, 0.319, 0.356}],
          {_, _, reach, radius} <- dots,
          reach >= from and reach < to do
        assert radius > least - 0.002 and radius < most + 0.002
      end
    end
  end

  # ggsketch draws no arrow. One as faint as a dot is lost among them.
  test "a sprayed line's arrowhead is as opaque as the line" do
    {:ok, arrow} = Mark.validate_arrow([])
    line = %{@line | opacity: 0.5, arrow: Mark.head(arrow, "#123456", 0.5)}

    assert [head] =
             line |> spray(arrow: arrow) |> Enum.filter(fn shape -> is_struct(shape, Line) end)

    assert head.opacity == 0.5
    assert length(spray(line, arrow: arrow)) == 1761
  end

  # Golden: the dots of a corner and of a puff at roughness 1, from a fixed seed, moved by a change to
  # a calibration or the random draws' order, and rewritten then (`GigSketchTest.Snapshot`).
  test "a spray's drawing is its snapshot" do
    drawn =
      for points <- [[{0.0, 0.0}, {6.0, 3.0}, {9.0, -2.0}], [{5.0, 5.0}, {5.0, 5.0}]] do
        for dot <- spray(%{@line | points: points}, roughness: 1),
            do: {dot.x, dot.y, dot.radius, dot.fill_opacity}
      end

    assert_snapshot("spray", drawn)
  end
end

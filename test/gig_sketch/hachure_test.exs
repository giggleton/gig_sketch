defmodule GigSketch.HachureTest do
  use ExUnit.Case, async: true

  alias GigSketch.Hachure

  # ggsketch's probes drew a 4 in square at x 3–7 in and y 2–6 in of a panel filling the drawing,
  # so in points from the panel's corner it runs 216–504 across and 144–432 up.
  @square [{216.0, 144.0}, {504.0, 144.0}, {504.0, 432.0}, {216.0, 432.0}]
  @gap 28.8

  describe "default_gap/1" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe1.R and probe3.R: 15% of the smaller
    # side, a 4 in side 0.4 in and a 2 in side 0.3 in; the docs give the clamp to 0.04–0.4 in.
    test "is 15% of the shape's smaller side, between 0.04 and 0.4 inches, in points" do
      rectangle = fn width, height ->
        [[{0.0, 0.0}, {width, 0.0}, {width, height}, {0.0, height}]]
      end

      assert Hachure.default_gap(rectangle.(288.0, 360.0)) == 28.8
      assert_in_delta Hachure.default_gap(rectangle.(500.0, 144.0)), 21.6, 1.0e-12
      assert Hachure.default_gap(rectangle.(10.0, 10.0)) == 2.88
    end
  end

  describe "lines/3" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe1.R, a 0° fill: the scan lines at
    # whole gaps from the panel's corner, the first on the bottom edge and none on the top one.
    test "at 0° crosses the shape at every whole gap up from the box's corner, edge to edge" do
      lines = Hachure.lines([@square], @gap, 0)

      assert Enum.map(lines, fn {{_x, from_y}, _to} -> Float.round(from_y, 9) end) ==
               Enum.map(5..14, fn step -> Float.round(step * @gap, 9) end)

      assert Enum.all?(lines, fn {{from_x, _from_y}, {to_x, _to_y}} ->
               abs(from_x - 216) < 1.0e-9 and abs(to_x - 504) < 1.0e-9
             end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R's q_sq90: ten lines at 3.2 to
    # 6.8 in across, each running the square's height.
    test "at 90° crosses it at every whole gap across, bottom to top" do
      lines = Hachure.lines([@square], @gap, 90)

      crossings =
        lines
        |> Enum.map(fn {{from_x, _from_y}, _to} -> Float.round(from_x, 6) end)
        |> Enum.sort()

      assert crossings == Enum.map(8..17, fn step -> Float.round(step * @gap, 6) end)

      assert Enum.all?(lines, fn {{_from_x, from_y}, {_to_x, to_y}} ->
               abs(min(from_y, to_y) - 144) < 1.0e-9 and abs(max(from_y, to_y) - 432) < 1.0e-9
             end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R's q_sq45: its thirteen lines lie
    # on the scan levels -7 to 5 gaps (y - x over the square root of 2); gig_sketch's lie on the
    # same and on -8, a short line at the bottom right corner where ggsketch's stale crossings
    # meet and drop it. ggsketch's ends miss the outline by up to 15.6 pt (decision S5); these
    # end on it.
    test "at 45° lies on ggsketch's scan levels and ends on the outline" do
      lines = Hachure.lines([@square], @gap, 45)

      levels =
        Enum.map(lines, fn {{from_x, from_y}, {to_x, to_y}} ->
          assert_in_delta from_y - from_x, to_y - to_x, 1.0e-9
          round((from_y - from_x) / :math.sqrt(2) / @gap)
        end)

      assert Enum.sort(levels) == Enum.to_list(-8..5)
      assert Enum.all?(lines, fn {from, to} -> on_square?(from) and on_square?(to) end)
    end

    test "leaves a ring inside another unfilled" do
      hole = [{288.0, 216.0}, {432.0, 216.0}, {432.0, 360.0}, {288.0, 360.0}]

      for {{from_x, from_y}, {to_x, to_y}} <- Hachure.lines([@square, hole], @gap, 0),
          from_y > 216 and from_y < 360 do
        assert {from_x, to_x} in [{216.0, 288.0}, {432.0, 504.0}]
        assert from_y == to_y
      end
    end

    test "draws nothing for a shape with no height across the lines" do
      assert Hachure.lines([[{0.0, 10.0}, {100.0, 10.0}]], @gap, 0) == []
      assert Hachure.lines([[{0, 10}, {100, 10.0}]], @gap, 0) == []
      assert Hachure.lines([], @gap, 45) == []
    end
  end

  defp on_square?({x, y}) do
    inside? = x > 216 - 1.0e-9 and x < 504 + 1.0e-9 and y > 144 - 1.0e-9 and y < 432 + 1.0e-9

    on_edge? =
      Enum.any?([abs(x - 216), abs(x - 504), abs(y - 144), abs(y - 432)], fn gap ->
        gap < 1.0e-9
      end)

    inside? and on_edge?
  end
end

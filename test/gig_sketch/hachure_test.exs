defmodule GigSketch.HachureTest do
  use ExUnit.Case, async: true

  import GigSketchTest.Snapshot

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

    test "measures the shape's sides wherever it lies" do
      assert_in_delta Hachure.default_gap([[{100.0, 50.0}, {400.0, 50.0}, {400.0, 90.0}]]),
                      6.0,
                      1.0e-12

      assert_in_delta Hachure.default_gap([[{100.0, 50.0}, {130.0, 50.0}, {130.0, 450.0}]]),
                      4.5,
                      1.0e-12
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

    # A ring turning as the outer one does adds a turn, so by the winding rule it is no hole; one
    # turning back takes the turn away again and is.
    test "by the winding rule leaves clear only a ring turning back" do
      hole = [{288.0, 216.0}, {432.0, 216.0}, {432.0, 360.0}, {288.0, 360.0}]

      across = fn lines ->
        lines
        |> Enum.filter(fn {{_from_x, y}, _to} -> y > 216 and y < 360 end)
        |> Enum.map(fn {{from_x, _from_y}, {to_x, _to_y}} -> {from_x, to_x} end)
        |> Enum.uniq()
      end

      assert across.(Hachure.lines([@square, hole], @gap, 0, :winding)) == [{216.0, 504.0}]

      assert across.(Hachure.lines([@square, Enum.reverse(hole)], @gap, 0, :winding)) ==
               [{216.0, 288.0}, {432.0, 504.0}]

      assert across.(Hachure.lines([@square, hole], @gap, 0)) == [{216.0, 288.0}, {432.0, 504.0}]
    end

    test "draws nothing for a shape with no height across the lines" do
      assert Hachure.lines([[{0.0, 10.0}, {100.0, 10.0}]], @gap, 0) == []
      assert Hachure.lines([[{0, 10}, {100, 10.0}]], @gap, 0) == []
      assert Hachure.lines([], @gap, 45) == []
      assert Hachure.lines([[]], @gap, 45) == []
    end

    test "takes only a gap above 0, which the scan lines step by" do
      assert_raise FunctionClauseError, fn -> Hachure.lines([@square], 0, 45) end

      assert length(Hachure.lines([[{0.0, 0.0}, {2.0, 0.0}, {2.0, 2.0}, {0.0, 2.0}]], 0.5, 0)) ==
               4
    end

    # The tests above match the lines to ggsketch's; these pin the scan's arithmetic and its
    # tolerances, for a shape with a hole and a notch, at an angle off the axes, and for corners
    # just off the scan lines. Golden: gig_sketch's own lines, `test/snapshots/hachure_lines.term`,
    # moved only by a change made on purpose to the scan, and rewritten then
    # (`GigSketchTest.Snapshot`).
    test "for shapes off the axes and corners near the scan lines" do
      notched = [{0.0, 0.0}, {120.0, 0.0}, {120.0, 80.0}, {60.0, 30.0}, {0.0, 80.0}]
      hole = [{20.0, 10.0}, {40.0, 10.0}, {40.0, 20.0}, {20.0, 20.0}]
      near_levels = [{0.0, 0.0}, {40.0, 10.5}, {80.0, 0.0}, {80.0, 39.5}, {0.0, 40.0}]
      spike = [{0.0, 0.0}, {100.0, 3.0}, {0.0, 6.0}]

      assert_snapshot("hachure_lines", [
        Hachure.lines([notched, hole], 7.3, 30),
        Hachure.lines([near_levels], 10.0, 0),
        Hachure.lines([spike], 2.0, -20)
      ])
    end
  end

  describe "inside?/3" do
    # A U: a notch 100 pt wide cut down from the top to 60 pt above the bottom.
    @u [
      {0.0, 0.0},
      {300.0, 0.0},
      {300.0, 200.0},
      {200.0, 200.0},
      {200.0, 60.0},
      {100.0, 60.0},
      {100.0, 200.0},
      {0.0, 200.0}
    ]

    test "keeps a line between two places on the outline that runs through the shape" do
      assert Hachure.inside?([@u], {{300.0, 40.0}, {0.0, 60.0}}, :evenodd)
      assert Hachure.inside?([@u], {{0.0, 20.0}, {300.0, 20.0}}, :evenodd)
    end

    test "refuses one that crosses a notch, wholly or in part" do
      refute Hachure.inside?([@u], {{100.0, 80.0}, {200.0, 80.0}}, :evenodd)
      refute Hachure.inside?([@u], {{300.0, 60.0}, {0.0, 80.0}}, :evenodd)
      refute Hachure.inside?([@u], {{50.0, 100.0}, {150.0, 30.0}}, :evenodd)
    end

    test "counts a line along the outline, or through a corner of it, inside" do
      assert Hachure.inside?([@u], {{300.0, 60.0}, {300.0, 80.0}}, :evenodd)
      assert Hachure.inside?([@u], {{0.0, 60.0}, {200.0, 60.0}}, :evenodd)
    end

    test "refuses a line round the outside of a corner, its ends on the outline" do
      refute Hachure.inside?([@u], {{100.0, 100.0}, {200.0, 100.0}}, :evenodd)
    end

    test "leaves a hole by the even-odd rule, and fills a ring wound the same way by winding" do
      hole = [{100.0, 50.0}, {200.0, 50.0}, {200.0, 150.0}, {100.0, 150.0}]
      outer = [{0.0, 0.0}, {300.0, 0.0}, {300.0, 200.0}, {0.0, 200.0}]
      across = {{0.0, 100.0}, {300.0, 100.0}}

      refute Hachure.inside?([outer, hole], across, :evenodd)
      assert Hachure.inside?([outer, hole], across, :winding)
      refute Hachure.inside?([outer, Enum.reverse(hole)], across, :winding)
    end

    test "judges the line alone, not where it would run on past either end" do
      # A comb: a notch 10 pt wide, just past the line's end, and just before it turned round.
      comb = [
        {0.0, 0.0},
        {300.0, 0.0},
        {300.0, 200.0},
        {110.0, 200.0},
        {110.0, 60.0},
        {100.0, 60.0},
        {100.0, 200.0},
        {0.0, 200.0}
      ]

      assert Hachure.inside?([comb], {{60.0, 150.0}, {95.0, 150.0}}, :evenodd)
      assert Hachure.inside?([comb], {{95.0, 150.0}, {60.0, 150.0}}, :evenodd)
    end

    test "refuses a line along a side that runs on past its corner, whichever way the ring turns" do
      square = [{0.0, 0.0}, {100.0, 0.0}, {100.0, 100.0}, {0.0, 100.0}]
      along = {{20.0, 0.0}, {120.0, 0.0}}

      refute Hachure.inside?([square], along, :evenodd)
      refute Hachure.inside?([Enum.reverse(square)], along, :evenodd)
    end

    test "refuses a line in line with a side but beyond either of its ends" do
      square = [{0.0, 0.0}, {100.0, 0.0}, {100.0, 100.0}, {0.0, 100.0}]

      refute Hachure.inside?([square], {{110.0, 100.0}, {150.0, 100.0}}, :evenodd)
      refute Hachure.inside?([square], {{-50.0, 100.0}, {-10.0, 100.0}}, :evenodd)
    end

    test "counts a line on a side inside only within a millionth of a point of it" do
      unit = [{0.0, 0.0}, {1.0, 0.0}, {1.0, 1.0}, {0.0, 1.0}]
      square = [{0.0, 0.0}, {100.0, 0.0}, {100.0, 100.0}, {0.0, 100.0}]

      assert Hachure.inside?([unit], {{0.0, 1.0}, {1.0, 1.0}}, :evenodd)
      refute Hachure.inside?([square], {{20.0, 100.5}, {80.0, 100.5}}, :evenodd)
    end

    test "takes a corner given twice, and a ring with none" do
      doubled = [{0.0, 0.0}, {100.0, 0.0}, {100.0, 0.0}, {100.0, 100.0}, {0.0, 100.0}]

      assert Hachure.inside?([doubled, []], {{20.0, 50.0}, {80.0, 50.0}}, :evenodd)
      refute Hachure.inside?([doubled, []], {{80.0, 50.0}, {120.0, 50.0}}, :evenodd)
    end

    test "places a slanted side where it runs" do
      triangle = [{0.0, 10.0}, {100.0, 10.0}, {0.0, 110.0}]

      for rule <- [:evenodd, :winding] do
        assert Hachure.inside?([triangle], {{58.0, 45.0}, {62.0, 45.0}}, rule)
        refute Hachure.inside?([triangle], {{71.0, 40.0}, {75.0, 40.0}}, rule)
        refute Hachure.inside?([triangle], {{83.0, 40.0}, {87.0, 40.0}}, rule)
      end
    end
  end

  describe "covers?/3" do
    test "covers a place inside the shape or on its outline, and none outside or in a hole" do
      outer = [{0.0, 0.0}, {300.0, 0.0}, {300.0, 200.0}, {0.0, 200.0}]
      hole = [{100.0, 50.0}, {200.0, 50.0}, {200.0, 150.0}, {100.0, 150.0}]

      assert Hachure.covers?([outer, hole], {50.0, 100.0}, :evenodd)
      assert Hachure.covers?([outer, hole], {300.0, 120.0}, :evenodd)
      assert Hachure.covers?([outer, hole], {100.0, 100.0}, :evenodd)
      refute Hachure.covers?([outer, hole], {310.0, 100.0}, :evenodd)
      refute Hachure.covers?([outer, hole], {150.0, 100.0}, :evenodd)
      assert Hachure.covers?([outer, hole], {150.0, 100.0}, :winding)
    end
  end

  describe "across/4" do
    test "runs the line through a place at its angle from edge to edge" do
      box = [[{0.0, 0.0}, {300.0, 0.0}, {300.0, 200.0}, {0.0, 200.0}]]

      assert_runs(Hachure.across(box, {100.0, 50.0}, 0, :evenodd), [{{0.0, 50.0}, {300.0, 50.0}}])

      assert_runs(Hachure.across(box, {100.0, 50.0}, 90, :evenodd), [
        {{100.0, 0.0}, {100.0, 200.0}}
      ])

      assert_runs(Hachure.across(box, {150.0, 100.0}, 45, :evenodd), [
        {{50.0, 0.0}, {250.0, 200.0}}
      ])

      assert Hachure.across(box, {100.0, 250.0}, 0, :evenodd) == []
    end

    test "leaves out a hole by the even-odd rule, and runs on through one wound the same way" do
      outer = [{0.0, 0.0}, {300.0, 0.0}, {300.0, 200.0}, {0.0, 200.0}]
      hole = [{100.0, 50.0}, {200.0, 50.0}, {200.0, 150.0}, {100.0, 150.0}]

      assert_runs(Hachure.across([outer, hole], {50.0, 100.0}, 0, :evenodd), [
        {{0.0, 100.0}, {100.0, 100.0}},
        {{200.0, 100.0}, {300.0, 100.0}}
      ])

      assert_runs(Hachure.across([outer, hole], {50.0, 100.0}, 0, :winding), [
        {{0.0, 100.0}, {300.0, 100.0}}
      ])
    end
  end

  describe "overlap/4" do
    @unit [{0.0, 0.0}, {10.0, 0.0}, {10.0, 10.0}, {0.0, 10.0}]

    test "is the places inside both shapes, one ring where they are one piece" do
      shifted = [{5.0, 5.0}, {15.0, 5.0}, {15.0, 15.0}, {5.0, 15.0}]

      assert_ring(Hachure.overlap([@unit], :evenodd, [shifted], :evenodd), [
        [{5.0, 5.0}, {10.0, 5.0}, {10.0, 10.0}, {5.0, 10.0}]
      ])

      inner = [{2.0, 3.0}, {7.0, 3.0}, {7.0, 9.0}, {2.0, 9.0}]
      assert_ring(Hachure.overlap([@unit], :evenodd, [inner], :evenodd), [inner])

      assert Hachure.overlap(
               [@unit],
               :evenodd,
               [[{20.0, 0.0}, {30.0, 0.0}, {25.0, 5.0}]],
               :evenodd
             ) == []
    end

    test "joins the bands into rings with corners only where an edge changes, wherever they lie" do
      diamond = [{5.0, -2.0}, {12.0, 5.0}, {5.0, 12.0}, {-2.0, 5.0}]

      corners = [
        {3.0, 0.0},
        {7.0, 0.0},
        {10.0, 3.0},
        {10.0, 7.0},
        {7.0, 10.0},
        {3.0, 10.0},
        {0.0, 7.0},
        {0.0, 3.0}
      ]

      moved = fn points -> Enum.map(points, fn {x, y} -> {x + 100.0, y + 50.0} end) end

      assert_ring(Hachure.overlap([@unit], :evenodd, [diamond], :evenodd), [corners])

      assert_ring(Hachure.overlap([moved.(@unit)], :evenodd, [moved.(diamond)], :evenodd), [
        moved.(corners)
      ])
    end

    # A piece meets the ring below only where both its ends do, exactly: a step half a point wide
    # on either side starts a ring of its own.
    test "starts a new ring where a side steps, however little" do
      big = [{-5.0, -5.0}, {20.0, -5.0}, {20.0, 20.0}, {-5.0, 20.0}]
      right = [{0.0, 0.0}, {10.0, 0.0}, {10.0, 5.0}, {10.5, 5.0}, {10.5, 10.0}, {0.0, 10.0}]
      left = [{0.0, 0.0}, {10.0, 0.0}, {10.0, 10.0}, {-0.5, 10.0}, {-0.5, 5.0}, {0.0, 5.0}]

      for {shape, upper} <- [
            {right, [{0.0, 5.0}, {10.5, 5.0}, {10.5, 10.0}, {0.0, 10.0}]},
            {left, [{-0.5, 5.0}, {10.0, 5.0}, {10.0, 10.0}, {-0.5, 10.0}]}
          ] do
        pieces = Hachure.overlap([big], :evenodd, [shape], :evenodd)
        assert_ring(pieces, [[{0.0, 0.0}, {10.0, 0.0}, {10.0, 5.0}, {0.0, 5.0}], upper])
        assert Hachure.area(pieces, :evenodd) == 102.5
      end
    end

    # The two edges cross a quarter of a point from where either ends, so the band must be cut
    # where they cross for each half to be bounded by the right one.
    test "cuts where two edges cross, however near" do
      sliver = [{0.0, 4.0}, {9.75, 4.0}, {10.25, 4.5}, {0.0, 4.5}]

      assert_in_delta Hachure.area(
                        Hachure.overlap([@unit], :evenodd, [sliver], :evenodd),
                        :evenodd
                      ),
                      5.0 - 0.25 * 0.25 / 2,
                      1.0e-9
    end

    test "is in pieces where the shapes overlap apart, a notch between them" do
      u = [
        {0.0, 0.0},
        {30.0, 0.0},
        {30.0, 30.0},
        {20.0, 30.0},
        {20.0, 10.0},
        {10.0, 10.0},
        {10.0, 30.0},
        {0.0, 30.0}
      ]

      bar = [{-5.0, 15.0}, {35.0, 15.0}, {35.0, 25.0}, {-5.0, 25.0}]

      assert_ring(Hachure.overlap([u], :evenodd, [bar], :evenodd), [
        [{0.0, 15.0}, {10.0, 15.0}, {10.0, 25.0}, {0.0, 25.0}],
        [{20.0, 15.0}, {30.0, 15.0}, {30.0, 25.0}, {20.0, 25.0}]
      ])
    end

    test "leaves out a hole by the even-odd rule, and fills one wound the same way by winding" do
      outer = [{0.0, 0.0}, {30.0, 0.0}, {30.0, 30.0}, {0.0, 30.0}]
      hole = [{10.0, 10.0}, {20.0, 10.0}, {20.0, 20.0}, {10.0, 20.0}]
      big = [[{-5.0, -5.0}, {35.0, -5.0}, {35.0, 35.0}, {-5.0, 35.0}]]

      assert Hachure.area(Hachure.overlap([outer, hole], :evenodd, big, :evenodd), :evenodd) ==
               800.0

      assert Hachure.area(Hachure.overlap([outer, hole], :winding, big, :evenodd), :evenodd) ==
               900.0

      assert Hachure.area(Hachure.overlap(big, :evenodd, [outer, hole], :evenodd), :evenodd) ==
               800.0

      assert Hachure.area(Hachure.overlap(big, :evenodd, [outer, hole], :winding), :evenodd) ==
               900.0
    end
  end

  describe "area/2" do
    test "is the area the shape covers by its rule" do
      u = [
        {0.0, 0.0},
        {30.0, 0.0},
        {30.0, 30.0},
        {20.0, 30.0},
        {20.0, 10.0},
        {10.0, 10.0},
        {10.0, 30.0},
        {0.0, 30.0}
      ]

      outer = [{0.0, 0.0}, {30.0, 0.0}, {30.0, 30.0}, {0.0, 30.0}]
      hole = [{10.0, 10.0}, {20.0, 10.0}, {20.0, 20.0}, {10.0, 20.0}]

      assert Hachure.area([u], :evenodd) == 700.0
      assert Hachure.area([[{0.0, 0.0}, {6.0, 0.0}, {0.0, 6.0}]], :evenodd) == 18.0
      assert Hachure.area([outer, hole], :evenodd) == 800.0
      assert Hachure.area([outer, hole], :winding) == 900.0
      assert Hachure.area([outer, Enum.reverse(hole)], :winding) == 800.0
    end

    test "counts a ring that crosses itself as it winds" do
      bow = [{0.0, 0.0}, {10.0, 10.0}, {10.0, 0.0}, {0.0, 10.0}]
      assert_in_delta Hachure.area([bow], :evenodd), 50.0, 1.0e-9
    end
  end

  describe "clear?/4" do
    test "is a circle wholly inside the shape, its edge touching the outline at most" do
      outer = [{0.0, 0.0}, {30.0, 0.0}, {30.0, 30.0}, {0.0, 30.0}]
      hole = [{10.0, 10.0}, {20.0, 10.0}, {20.0, 20.0}, {10.0, 20.0}]

      assert Hachure.clear?([outer], {15.0, 15.0}, 15.0, :evenodd)
      refute Hachure.clear?([outer], {15.0, 15.0}, 15.1, :evenodd)
      assert Hachure.clear?([outer, hole], {5.0, 5.0}, 5.0, :evenodd)
      refute Hachure.clear?([outer, hole], {5.0, 15.0}, 5.1, :evenodd)
      refute Hachure.clear?([outer, hole], {15.0, 15.0}, 1.0, :evenodd)
      assert Hachure.clear?([outer, hole], {15.0, 15.0}, 1.0, :winding)
      refute Hachure.clear?([outer], {40.0, 15.0}, 1.0, :evenodd)
      assert Hachure.clear?([outer], {0.0, 15.0}, 0.0, :evenodd)
    end
  end

  # Rings, in any order, each one of the expected: its corners from any of them on, either way round.
  defp assert_ring(rings, expected) do
    assert length(rings) == length(expected)

    for corners <- expected do
      assert Enum.any?(rings, fn ring -> same_ring?(ring, corners) end),
             "no ring #{inspect(corners)} in #{inspect(rings)}"
    end
  end

  defp same_ring?(ring, corners) when length(ring) != length(corners), do: false

  defp same_ring?(ring, corners) do
    Enum.any?(0..(length(ring) - 1), fn start ->
      turned = Enum.drop(ring, start) ++ Enum.take(ring, start)

      Enum.all?(Enum.zip_with(turned, corners, &near?/2)) or
        Enum.all?(Enum.zip_with([hd(turned) | Enum.reverse(tl(turned))], corners, &near?/2))
    end)
  end

  defp near?({x, y}, {other_x, other_y}),
    do: abs(x - other_x) < 1.0e-9 and abs(y - other_y) < 1.0e-9

  defp assert_runs(runs, expected) do
    assert length(runs) == length(expected)

    Enum.zip_with(runs, expected, fn {{from_x, from_y}, {to_x, to_y}}, {{x0, y0}, {x1, y1}} ->
      for {value, want} <- [{from_x, x0}, {from_y, y0}, {to_x, x1}, {to_y, y1}],
          do: assert_in_delta(value, want, 1.0e-9)
    end)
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

defmodule GigSketch.SketchTest do
  use ExUnit.Case, async: true

  alias Giggly.Drawing.{Circle, Line, Path, Polygon, Rectangle, Segment}
  alias Giggly.Plot
  alias GigSketch.{Hachure, Sketch}

  @size {720.0, 576.0}
  # ggsketch's probes' 4 in square, in points from the panel's corner.
  @square %Rectangle{xmin: 216.0, xmax: 504.0, ymin: 144.0, ymax: 432.0, fill: "#FF0000"}
  @corners [{216.0, 144.0}, {504.0, 144.0}, {504.0, 432.0}, {216.0, 432.0}]

  describe "restyle/3" do
    test "draws a line as its passes' strokes in its look, its arrow on the first only" do
      line = %Line{
        points: [{0.0, 0.0}, {72.0, 36.0}, {144.0, 0.0}],
        color: "#123456",
        opacity: 0.5,
        stroke_width: 2.0,
        dashes: [3.0, 1.0],
        arrow: :head
      }

      [first, second] = Sketch.restyle(%Sketch{passes: 2}, [line], @size)

      for stroke <- [first, second] do
        assert {stroke.color, stroke.opacity, stroke.stroke_width, stroke.dashes} ==
                 {"#123456", 0.5, 2.0, [3.0, 1.0]}
      end

      assert {first.arrow, second.arrow} == {:head, :none}
      refute first.points == second.points
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe1.R and probe8.R: a path is one stroke
    # a pass along all of it, 10 points an inch; at roughness 0 it runs along its segments, its
    # corner sharp and one of its points. Ours share the corner's point between its segments'.
    test "draws a path as one stroke along all of it, its corners sharp at roughness 0" do
      line = %Line{points: [{0.0, 0.0}, {216.0, 0.0}, {216.0, 144.0}]}
      [stroke] = Sketch.restyle(%Sketch{roughness: 0, passes: 1}, [line], @size)

      assert length(stroke.points) == 30 + 20 - 1
      assert hd(stroke.points) == {0.0, 0.0}
      {corner_x, corner_y} = Enum.at(stroke.points, 29)
      assert_in_delta corner_x, 216, 1.0e-9
      assert_in_delta corner_y, 0, 1.0e-9

      assert Enum.all?(stroke.points, fn {x, y} ->
               (abs(y) < 1.0e-9 and x <= 216 + 1.0e-9) or abs(x - 216) < 1.0e-9
             end)
    end

    test "draws a segment as a line from its start to its end" do
      segment = %Segment{from: {10.0, 10.0}, to: {82.0, 10.0}, color: "#00FF00"}
      strokes = Sketch.restyle(%Sketch{roughness: 0}, [segment], @size)

      assert length(strokes) == 2

      assert Enum.all?(strokes, fn stroke ->
               stroke.color == "#00FF00" and hd(stroke.points) == {10.0, 10.0}
             end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R and probe8.R: the hachure lines
    # first, one stroke each, in the fill's colour 1.07 pt wide (fill weight 0.5 mm), straight at
    # roughness 0; then the outline's two strokes in its colour.
    test "fills a rectangle with hachure lines in the fill's colour before its outline" do
      drawn = Sketch.restyle(%Sketch{roughness: 0}, [@square], @size)
      {hachure, outline} = Enum.split_while(drawn, fn line -> line.color == "#FF0000" end)

      assert Enum.map(hachure, fn line -> List.to_tuple(line.points) end) ==
               Hachure.lines([@corners], 28.8, 45)

      assert Enum.all?(hachure, fn line -> abs(line.stroke_width - 1.067) < 1.0e-3 end)
      assert Enum.map(outline, fn line -> line.color end) == ["#000000", "#000000"]
    end

    test "draws each hachure line rough, one stroke apiece, at a roughness above 0" do
      drawn = Sketch.restyle(%Sketch{}, [@square], @size)
      hachure = Enum.filter(drawn, fn line -> line.color == "#FF0000" end)

      straight = Hachure.lines([@corners], 28.8, 45)

      assert length(hachure) == length(straight)

      assert Enum.zip_with(hachure, straight, fn line, {from, to} ->
               hd(line.points) != from and List.last(line.points) != to
             end)
             |> Enum.all?()

      assert Enum.zip_with(hachure, straight, fn line, {from, to} ->
               distance(hd(line.points), from) < distance(hd(line.points), to)
             end)
             |> Enum.all?()
    end

    test "cross-hatches at the angle and the angle plus 90" do
      sketch = %Sketch{roughness: 0, fill_style: :cross_hatch, hachure_angle: 30}
      drawn = Sketch.restyle(sketch, [@square], @size)
      hachure = Enum.filter(drawn, fn line -> line.color == "#FF0000" end)

      assert Enum.map(hachure, fn line -> List.to_tuple(line.points) end) ==
               Hachure.lines([@corners], 28.8, 30) ++ Hachure.lines([@corners], 28.8, 120)
    end

    test "takes a gap given in points" do
      drawn = Sketch.restyle(%Sketch{roughness: 0, hachure_gap: 10.0}, [@square], @size)
      hachure = Enum.filter(drawn, fn line -> line.color == "#FF0000" end)

      assert length(hachure) == length(Hachure.lines([@corners], 10.0, 45))
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe8.R: a solid fill is a polygon with
    # no stroke through the first outline stroke's points, drawn before the outlines.
    test "fills solid inside the first outline stroke" do
      [fill, first, _second] = Sketch.restyle(%Sketch{fill_style: :solid}, [@square], @size)

      assert %Polygon{fill: "#FF0000", color: :none} = fill
      assert fill.points == first.points
    end

    # A path's rings are each outlined by hand, and its hachure crosses them together by its
    # rule, its gap worked out from all of them; solid, it is filled inside each ring's first
    # stroke by its rule.
    test "draws a path's rings each by hand, filled together by its rule" do
      hole = [{288.0, 216.0}, {432.0, 216.0}, {432.0, 360.0}, {288.0, 360.0}]

      for rule <- [:evenodd, :winding] do
        path = %Path{rings: [@corners, Enum.reverse(hole)], rule: rule, fill: "#FF0000"}
        drawn = Sketch.restyle(%Sketch{roughness: 0}, [path], @size)
        {hachure, outline} = Enum.split_while(drawn, fn line -> line.color == "#FF0000" end)

        assert Enum.map(hachure, fn line -> List.to_tuple(line.points) end) ==
                 Hachure.lines([@corners, Enum.reverse(hole)], 28.8, 45, rule)

        assert length(outline) == 4
      end

      path = %Path{rings: [@corners, hole], rule: :winding, fill: "#FF0000"}

      [fill, first, _second, inner, _inner_second] =
        Sketch.restyle(%Sketch{fill_style: :solid}, [path], @size)

      assert %Path{fill: "#FF0000", color: :none, rule: :winding} = fill
      assert fill.rings == [first.points, inner.points]
    end

    test "draws no fill for a shape with none, and no outline for one with no colour" do
      unfilled = Sketch.restyle(%Sketch{}, [%{@square | fill: :none}], @size)
      assert Enum.map(unfilled, fn line -> line.color end) == ["#000000", "#000000"]

      triangle = %Polygon{
        points: [{0.0, 0.0}, {144.0, 0.0}, {72.0, 144.0}],
        fill: "#0000FF",
        color: :none
      }

      assert Enum.all?(Sketch.restyle(%Sketch{}, [triangle], @size), fn line ->
               line.color == "#0000FF"
             end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe7.R and probe8.R: a point is its
    # passes' loops in its colour, with no fill, a shape 21 point's fill too.
    test "draws a circle as loops in its colour, or its fill's where it has none, never filled" do
      circle = %Circle{x: 100.0, y: 100.0, radius: 20.0, fill: "#FF0000", color: "#000000"}

      assert [%Line{color: "#000000"}, %Line{color: "#000000"}] =
               Sketch.restyle(%Sketch{}, [circle], @size)

      assert [%Line{color: "#FF0000"}, %Line{color: "#FF0000"}] =
               Sketch.restyle(%Sketch{}, [%{circle | color: :none}], @size)
    end

    # At roughness 1 a loop strays a few points off its circle; drawn round another centre, or
    # at another radius, it strays tens.
    test "draws a circle's loops round its centre, about its radius from it" do
      circle = %Circle{x: 100.0, y: 50.0, radius: 20.0, color: "#000000"}

      points =
        Enum.flat_map(Sketch.restyle(%Sketch{}, [circle], @size), fn line -> line.points end)

      assert Enum.all?(points, fn point -> abs(distance(point, {100.0, 50.0}) - 20.0) < 5.0 end)
    end

    test "draws the same every time from the same seed, and otherwise from another" do
      shapes = [@square, %Line{points: [{0.0, 0.0}, {300.0, 50.0}]}]
      drawn = Sketch.restyle(%Sketch{seed: 3}, shapes, @size)

      assert Sketch.restyle(%Sketch{seed: 3}, shapes, @size) == drawn
      refute Sketch.restyle(%Sketch{seed: 4}, shapes, @size) == drawn
    end

    test "wobbles two like shapes differently" do
      line = %Line{points: [{0.0, 0.0}, {300.0, 0.0}]}
      [first, _, second, _] = Sketch.restyle(%Sketch{}, [line, line], @size)

      refute first.points == second.points
    end
  end

  describe "as a theme's style" do
    test "draws a plot's panel border as sketched loops" do
      svg =
        %{"x" => [1, 2], "y" => [1, 2]}
        |> Plot.new(%{x: "x", y: "y"})
        |> Plot.geom_point()
        |> Plot.theme_bw()
        |> Plot.theme(panel_border: [style: %Sketch{}])
        |> Giggly.to_svg()
        |> IO.iodata_to_binary()

      points_per_line =
        ~r/<polyline points='([^']*)'/
        |> Regex.scan(svg, capture: :all_but_first)
        |> Enum.map(fn [points] -> points |> String.split() |> length() end)

      assert Enum.count(points_per_line, fn count -> count > 100 end) == 2
    end
  end

  defp distance({x, y}, {other_x, other_y}),
    do: :math.sqrt((x - other_x) ** 2 + (y - other_y) ** 2)
end

defmodule GigSketch.SketchPaperTest do
  use ExUnit.Case, async: true

  alias Giggly.Drawing.{Circle, Line, Path, Polygon, Rectangle, Style}
  alias GigSketch.{Hachure, SketchPaper}

  # A panel 1 in square, off the box's corner by {10, 20}, so a ruling counted from the box's corner
  # and not the panel's shows.
  @square %Rectangle{xmin: 10.0, xmax: 82.0, ymin: 20.0, ymax: 92.0, fill: "#FCFBF7"}

  describe "a ruled paper" do
    # Golden: ggsketch 2.0.0 (R 4.6.1), paper_primitives(kind, 1, 1), look6/p5.R, its shares of the
    # panel times 72: each group's colour, its width in lwd and its lines' places, in the order
    # drawn. A line's width in points is 0.75 of its lwd.
    test "is ggsketch's, its spacing counted from the panel's left and bottom" do
      for {kind, color, places, strong_color, strong} <- [
            {:graph, "#D2E2D2", [8.64, 17.28, 25.92, 34.56, 51.84, 60.48, 69.12], "#A9C9A9",
             43.2},
            {:blueprint, "#3E6286", [11.52, 23.04, 34.56, 46.08, 69.12], "#82A3C5", 57.6},
            {:chalkboard, "#46564A", [12.96, 25.92, 38.88, 51.84], "#5F7363", 64.8}
          ] do
        assert ruling(kind, @square) ==
                 Enum.map(places, fn place -> {:upright, place, color, 0.3} end) ++
                   Enum.map(places, fn place -> {:level, place, color, 0.3} end) ++
                   [{:upright, strong, strong_color, 0.48}, {:level, strong, strong_color, 0.48}]
      end
    end

    # Golden: as above, paper_primitives("notebook", 1, 1): its lines counted down from the top.
    test "is a notebook's lines down from the top, and its margin over them" do
      assert ruling(:notebook, @square) == [
               {:level, 51.84, "#AEC8E2", 0.375},
               {:level, 31.68, "#AEC8E2", 0.375},
               {:level, 11.52, "#AEC8E2", 0.375},
               {:upright, 5.76, "#E2A9A9", 0.525}
             ]
    end

    test "has no line on its far edges, and one half a point short of them" do
      # Five of a graph's spacings are 43.2 points and two of a notebook's 40.32, so the last line of
      # each would lie on the edge.
      spaced = [8.64, 17.28, 25.92, 34.56]

      for {panel, strong} <- [
            {%{@square | xmax: 53.2, ymax: 63.2}, []},
            {%{@square | xmax: 53.7, ymax: 63.7}, [43.2]}
          ] do
        assert places(:graph, panel) ==
                 for(
                   places <- [spaced, strong],
                   way <- [:upright, :level],
                   place <- places,
                   do: {way, place}
                 )
      end

      assert [{:level, 20.16}, {:upright, _margin}] =
               places(:notebook, %{@square | ymax: 60.32})
    end

    test "is cut to a polygon's outline" do
      # A triangle under the diagonal: an upright line runs up to it, a level one stops at it.
      triangle = %Polygon{points: [{0.0, 0.0}, {72.0, 0.0}, {0.0, 72.0}], fill: "#FCFBF7"}
      [^triangle | lines] = restyled(:chalkboard, triangle)

      ends =
        Enum.map(lines, fn %Line{points: points} ->
          points |> Enum.map(&rounded/1) |> Enum.sort()
        end)

      assert [{12.96, 0.0}, {12.96, 59.04}] in ends
      assert [{0.0, 12.96}, {59.04, 12.96}] in ends
      assert length(ends) == 10
    end
  end

  describe "a dotted paper" do
    # Golden: ggsketch 2.0.0 (R 4.6.1), paper_primitives("dotted", 0.5, 0.4): dots of grey72,
    # 0.007 in in radius, row by row from the bottom.
    test "is ggsketch's dots" do
      panel = %{@square | xmax: 46.0, ymax: 48.8}
      [^panel | dots] = restyled(:dotted, panel)

      assert Enum.map(dots, fn %Circle{} = dot -> rounded({dot.x - 10, dot.y - 20}) end) ==
               [{12.96, 12.96}, {25.92, 12.96}, {12.96, 25.92}, {25.92, 25.92}]

      assert dots
             |> Enum.map(fn dot -> {Float.round(dot.radius, 3), dot.fill, dot.color} end)
             |> Enum.uniq() == [{0.504, "#B8B8B8", :none}]
    end

    test "has no dot on its far edges" do
      panel = %{@square | xmax: 35.92, ymax: 45.92}
      [^panel | dots] = restyled(:dotted, panel)
      assert Enum.map(dots, fn dot -> rounded({dot.x - 10, dot.y - 20}) end) == [{12.96, 12.96}]
    end

    test "leaves out a dot outside a polygon" do
      triangle = %Polygon{points: [{0.0, 0.0}, {36.0, 0.0}, {0.0, 36.0}]}
      [^triangle | dots] = restyled(:dotted, triangle)
      assert Enum.map(dots, fn dot -> rounded({dot.x, dot.y}) end) == [{12.96, 12.96}]
    end
  end

  describe "an aged paper" do
    # Golden: ggsketch 2.0.0 (R 4.6.1), paper_primitives("aged") over 150 seeds on each of three
    # panels, look6/p2.R: seven blotches of #6B5836 at opacities 0.05 to 0.12, their middles 0.05 to
    # 0.95 of the way across and up, none reaching further than 0.14 of the panel to a side.
    test "has seven faint blotches in the panel, as wide as it is wide" do
      wide = %{@square | xmax: 730.0}

      for seed <- 1..40 do
        [^wide | blotches] = restyled(:aged, wide, seed)
        assert length(blotches) == 7

        for %Path{} = blotch <- blotches do
          {left, right, bottom, top} = extent(blotch)
          assert {blotch.fill, blotch.color} == {"#6B5836", :none}
          assert blotch.fill_opacity >= 0.05 and blotch.fill_opacity <= 0.12
          assert left >= 9.999 and right <= 730.001 and bottom >= 19.999 and top <= 92.001
          assert (right - left) / 720 <= 0.286 and (top - bottom) / 72 <= 0.286
        end
      end
    end

    # Golden: as above: half the width of a blotch is 0.081 of the panel's in the middle of 3,150,
    # from 0.047 at the 5th percentile to 0.12 at the 95th, and half its height 0.082, 0.047 and
    # 0.119 of the panel's; each has fourteen corners, so sides. One cut by the panel's edge is left out here.
    test "has blotches of ggsketch's sizes and corners" do
      whole =
        for seed <- 1..200,
            %Path{} = blotch <- tl(restyled(:aged, @square, seed)),
            {left, right, bottom, top} = extent(blotch),
            left > 10.001 and right < 81.999 and bottom > 20.001 and top < 91.999,
            do: {(right - left) / 144, (top - bottom) / 144, length(sides(blotch))}

      for {side, low, middle, high} <- [{0, 0.047, 0.081, 0.12}, {1, 0.047, 0.082, 0.119}] do
        sorted = whole |> Enum.map(fn blotch -> elem(blotch, side) end) |> Enum.sort()
        at = fn share -> Enum.at(sorted, round(share * (length(sorted) - 1))) end

        assert_in_delta at.(0.05), low, 0.01
        assert_in_delta at.(0.5), middle, 0.01
        assert_in_delta at.(0.95), high, 0.01
      end

      assert whole |> Enum.map(fn blotch -> elem(blotch, 2) end) |> Enum.uniq() == [14]
    end

    test "is blotched alike from one seed, and otherwise from another" do
      assert restyled(:aged, @square, 3) == restyled(:aged, @square, 3)
      assert restyled(:aged, @square, 3) != restyled(:aged, @square, 4)
    end

    test "leaves out a blotch that lies outside a polygon, and cuts one across its edge" do
      sliver = %Polygon{points: [{0.0, 0.0}, {72.0, 0.0}, {0.0, 1.0}, {0.0, 72.0}]}
      counts = Enum.map(1..20, fn seed -> length(restyled(:aged, sliver, seed)) - 1 end)
      assert Enum.min(counts) < 7

      for %Path{rings: rings} <- tl(restyled(:aged, sliver)), ring <- rings, {x, y} <- ring do
        assert Hachure.covers?([sliver.points], {x, y}, :evenodd) or
                 x < 1.0e-6 or y < 1.0e-6 or abs(y - (1 - x / 72)) < 1.0e-6
      end
    end
  end

  test "kraft paper is its ground alone" do
    assert restyled(:kraft, @square) == [@square]
  end

  test "a shape that is no rectangle or polygon is drawn as it is" do
    circle = %Circle{x: 36.0, y: 36.0, radius: 30.0}
    assert restyled(:graph, circle) == [circle]
  end

  defp restyled(kind, shape, seed \\ 1),
    do: Style.restyle(%SketchPaper{kind: kind, seed: seed}, [shape], {720.0, 576.0})

  defp places(kind, panel),
    do: Enum.map(ruling(kind, panel), fn {way, place, _color, _width} -> {way, place} end)

  # A panel's lines, each whether it is upright or level, its place from the panel's left or
  # bottom, its colour and its width; every one runs from edge to edge.
  defp ruling(kind, panel) do
    [^panel | lines] = restyled(kind, panel)

    Enum.map(lines, fn %Line{points: points} = line ->
      [{from_x, from_y}, {to_x, to_y}] = points |> Enum.map(&rounded/1) |> Enum.sort()

      {way, place} =
        if from_x == to_x do
          assert {from_y, to_y} == {panel.ymin, panel.ymax}
          {:upright, from_x - panel.xmin}
        else
          assert {from_y, from_x, to_x} == {to_y, panel.xmin, panel.xmax}
          {:level, from_y - panel.ymin}
        end

      {way, Float.round(place, 2), line.color, Float.round(line.stroke_width, 3)}
    end)
  end

  defp rounded({x, y}), do: {Float.round(x + 0.0, 2) + 0.0, Float.round(y + 0.0, 2) + 0.0}

  # The lines a blotch's sides lie on, each its slant and where it crosses y = 0. A blotch is drawn
  # as pieces that meet along level lines, which are no sides of it.
  defp sides(%Path{rings: rings}) do
    for ring <- rings,
        {{from_x, from_y}, {to_x, to_y}} <- Enum.zip(ring, tl(ring) ++ [hd(ring)]),
        abs(to_y - from_y) > 1.0e-6,
        slant = (to_x - from_x) / (to_y - from_y),
        uniq: true,
        do: {Float.round(slant, 4), Float.round(from_x - slant * from_y, 2)}
  end

  defp extent(%Path{rings: rings}) do
    points = Enum.concat(rings)
    {left, right} = points |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
    {bottom, top} = points |> Enum.map(fn {_x, y} -> y end) |> Enum.min_max()
    {left, right, bottom, top}
  end
end

defmodule GigSketch.SketchTest do
  use ExUnit.Case, async: true

  alias Giggly.Drawing.{Circle, Line, Path, Polygon, Rectangle, Segment}
  alias Giggly.Plot
  alias GigSketch.{Hachure, Oval, Sketch}

  @size {720.0, 576.0}
  # ggsketch's probes' 4 in square, in points from the panel's corner.
  @square %Rectangle{xmin: 216.0, xmax: 504.0, ymin: 144.0, ymax: 432.0, fill: "#FF0000"}
  # The pencil-shade probes' settings: level lines 0.1 in apart.
  @pencil %Sketch{fill_style: :pencil_shade, hachure_angle: 0, hachure_gap: 7.2}
  @water %Sketch{fill_style: :watercolor}
  # The scribble probes' settings: level lines 0.4 in apart.
  @scribble %Sketch{fill_style: :scribble, hachure_angle: 0, hachure_gap: 28.8}
  @corners [{216.0, 144.0}, {504.0, 144.0}, {504.0, 432.0}, {216.0, 432.0}]
  # A U, a notch cut down from its top to 60 pt above its bottom.
  @u %Polygon{
    points: [
      {0.0, 0.0},
      {300.0, 0.0},
      {300.0, 200.0},
      {200.0, 200.0},
      {200.0, 60.0},
      {100.0, 60.0},
      {100.0, 200.0},
      {0.0, 200.0}
    ],
    fill: "#FF0000"
  }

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
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" corner probes: each
    # corner a quarter of an ellipse, corner_radius of half the width across and of half the
    # height up, drawn through a place every 18°, so at 1 the mark is an ellipse; the hatching
    # ends on the rounded outline.
    test "rounds a rectangle's corners as ggsketch's, each from its own side" do
      wide = %Rectangle{xmin: 72.0, xmax: 648.0, ymin: 216.0, ymax: 360.0, fill: "#FF0000"}

      # Given from its right and its top, a rectangle is rounded alike.
      turned = %{@square | xmin: 504.0, xmax: 216.0, ymin: 432.0, ymax: 144.0}

      for {shape, share, places} <- [
            {@square, 0.5, 24},
            {wide, 0.25, 24},
            {wide, 1, 20},
            {turned, 0.5, 24}
          ] do
        ring = rounded_ring(shape, share)
        sketch = %Sketch{roughness: 0, passes: 1, hachure_angle: 0, corner_radius: share}
        drawn = Sketch.restyle(sketch, [shape], @size)
        {hachure, [outline]} = Enum.split_while(drawn, fn line -> line.color == "#FF0000" end)

        assert length(ring) == places

        for corner <- ring,
            do:
              assert(Enum.any?(outline.points, fn place -> distance(place, corner) < 1.0e-6 end))

        assert Enum.all?(outline.points, fn place -> on_ring?(place, ring) end)
        assert hachure != []

        assert Enum.all?(hachure, fn line ->
                 on_ring?(hd(line.points), ring) and on_ring?(List.last(line.points), ring)
               end)
      end
    end

    # A place given twice running would be a side of no length, drawn as a stroke of its own. At
    # 0.75 the tiny box's straight sides are 0.75 pt long: two places that near are still two.
    test "draws each place of a rounded outline once, however small the rectangle" do
      tiny = %Rectangle{xmin: 300.0, xmax: 303.0, ymin: 200.0, ymax: 203.0, fill: :none}

      for {shape, share} <- [{tiny, 0.5}, {tiny, 0.75}, {tiny, 1}, {@square, 1}, {@square, 0}] do
        ring = rounded_ring(shape, share)

        [outline] =
          Sketch.restyle(
            %Sketch{roughness: 0, passes: 1, corner_radius: share},
            [%{shape | fill: :none}],
            @size
          )

        for corner <- ring,
            do:
              assert(Enum.any?(outline.points, fn place -> distance(place, corner) < 1.0e-6 end))

        assert outline.points
               |> Enum.chunk_every(2, 1, :discard)
               |> Enum.all?(fn [place, next] -> distance(place, next) > 1.0e-6 end)
      end
    end

    test "draws a rectangle of no size alike, round-cornered or not" do
      dot = %Rectangle{xmin: 5.0, xmax: 5.0, ymin: 1.0, ymax: 1.0, fill: "#FF0000"}

      assert Sketch.restyle(%Sketch{corner_radius: 0.5}, [dot], @size) ==
               Sketch.restyle(%Sketch{}, [dot], @size)
    end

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

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes: dashes 0.8 of
    # the gap long with as long a space between, from each line's start, the last cut at its end.
    test "dashes each hachure line from its start, the last dash cut off at its end" do
      sketch = %Sketch{roughness: 0, fill_style: :dashed, hachure_angle: 0}
      dashes = fill(Sketch.restyle(sketch, [@square], @size))

      expected =
        for {{from_x, y}, _to} <- Hachure.lines([@corners], 28.8, 0),
            start <- [0.0, 46.08, 92.16, 138.24, 184.32, 230.4, 276.48] do
          [{from_x + start, y}, {from_x + min(start + 23.04, 288.0), y}]
        end

      assert length(dashes) == length(expected)

      for {line, points} <- Enum.zip(dashes, expected) do
        assert_points(line.points, points)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes: as many dots
    # as the gap goes into the line, rounded up, spread evenly from end to end, 0.15 of the gap in
    # radius; one in the middle of a line shorter than the gap. A loop is a spline through points
    # on its circle, so it sags off it a little between them.
    test "dots each hachure line from end to end, one in the middle of a short one" do
      sketch = %Sketch{roughness: 0, fill_style: :dots, hachure_angle: 0, hachure_gap: 32.0}
      dots = fill(Sketch.restyle(sketch, [@square], @size))
      lines = Hachure.lines([@corners], 32.0, 0)

      assert length(dots) == 9 * length(lines)

      expected =
        for {{from_x, y}, _to} <- lines, index <- 0..8, do: {from_x + 36.0 * index, y}

      for {dot, centre} <- Enum.zip(dots, expected) do
        assert Enum.all?(dot.points, fn point -> abs(distance(point, centre) - 4.8) < 0.1 end)
      end

      narrow = %Rectangle{xmin: 0.0, xmax: 20.0, ymin: 0.0, ymax: 100.0, fill: "#FF0000"}
      [first | _rest] = fill(Sketch.restyle(sketch, [narrow], @size))

      assert Enum.all?(first.points, fn point ->
               abs(distance(point, {10.0, 0.0}) - 4.8) < 0.1
             end)
    end

    test "draws no empty dash at the end of a line a whole number of dashes and spaces long" do
      sketch = %Sketch{roughness: 0, fill_style: :dashed, hachure_angle: 0, hachure_gap: 10.0}
      wide = %Rectangle{xmin: 0.0, xmax: 64.0, ymin: 0.0, ymax: 30.0, fill: "#FF0000"}
      dashes = fill(Sketch.restyle(sketch, [wide], @size))

      assert length(dashes) == 4 * length(Hachure.lines([corners(wide)], 10.0, 0))

      assert Enum.all?(dashes, fn %{points: [from, to]} ->
               abs(distance(from, to) - 8.0) < 1.0e-9
             end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes at 45°: dashes
    # and dots are laid along a slanted line as along a level one.
    test "dashes and dots a slanted hachure line along it" do
      sketch = %Sketch{roughness: 0, fill_style: :dashed, hachure_angle: 45}
      dashes = fill(Sketch.restyle(sketch, [@square], @size))

      expected =
        for {from, to} <- Hachure.lines([@corners], 28.8, 45),
            length = distance(from, to),
            start <-
              Stream.take_while(
                Stream.iterate(0.0, fn start -> start + 46.08 end),
                fn start -> start < length end
              ) do
          [toward(from, to, start), toward(from, to, min(start + 23.04, length))]
        end

      assert length(dashes) == length(expected)
      Enum.zip_with(dashes, expected, fn dash, points -> assert_points(dash.points, points) end)

      sketch = %{sketch | fill_style: :dots, hachure_gap: 32.0}
      dots = fill(Sketch.restyle(sketch, [@square], @size))

      centres =
        for {from, to} <- Hachure.lines([@corners], 32.0, 45),
            length = distance(from, to),
            count = ceil(length / 32.0),
            index <- 0..(count - 1)//1 do
          if count == 1,
            do: toward(from, to, length / 2),
            else: toward(from, to, length * index / (count - 1))
        end

      assert length(dots) == length(centres)

      Enum.zip_with(dots, centres, fn dot, centre ->
        assert Enum.all?(dot.points, fn point -> abs(distance(point, centre) - 4.8) < 0.1 end)
      end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" stipple probes: as
    # many dots as 1.1 times the shape's box's area over the gap squared, rounded down, at most
    # 3,000; 0.12 of the gap in radius.
    test "stipples as many dots as ggsketch, as big" do
      stipple = %Sketch{roughness: 0, fill_style: :stipple}

      for {xmin, xmax, ymin, ymax, gap, count} <- [
            {288.0, 432.0, 216.0, 360.0, :auto, 48},
            {72.0, 648.0, 216.0, 360.0, :auto, 195},
            {288.0, 324.0, 216.0, 252.0, 14.4, 6},
            {288.0, 324.0, 216.0, 252.0, 7.2, 27},
            {72.0, 648.0, 72.0, 504.0, 7.2, 3000}
          ] do
        box = %Rectangle{xmin: xmin, xmax: xmax, ymin: ymin, ymax: ymax, fill: "#FF0000"}
        dots = fill(Sketch.restyle(%{stipple | hachure_gap: gap}, [box], @size))

        assert length(dots) == count
      end

      for dot <- fill(Sketch.restyle(%{stipple | hachure_gap: 28.8}, [@square], @size)) do
        {left, right} = dot.points |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
        assert_in_delta (right - left) / 2, 3.456, 0.05
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" stipple probes: the
    # dots fall at random over the shape's box, a triangle keeping about half of 3,000 (1,485 to
    # 1,514 over three seeds), and as far apart as random places are.
    test "stipples at random over the shape, only inside it" do
      stipple = %Sketch{roughness: 0, fill_style: :stipple, hachure_gap: 4.83}
      triangle = %Polygon{points: [{144.0, 72.0}, {576.0, 72.0}, {144.0, 504.0}], fill: "#FF0000"}
      centres = Enum.map(fill(Sketch.restyle(stipple, [triangle], @size)), &dot_centre/1)

      assert length(centres) in 1400..1600
      # A loop runs a little past its start, so its points' mean is within a point of its place.
      assert Enum.all?(centres, fn {x, y} ->
               x > 143.0 and y > 71.0 and x - 144.0 + (y - 72.0) < 433.0
             end)

      square = fill(Sketch.restyle(%{stipple | hachure_gap: 7.2}, [@square], @size))

      quarters =
        Enum.frequencies_by(square, fn dot ->
          {x, y} = dot_centre(dot)
          {x < 360.0, y < 288.0}
        end)

      assert map_size(quarters) == 4
      assert Enum.all?(Map.values(quarters), fn count -> count in 380..500 end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" stipple probes on the
    # 4 in square at roughness 2: a dot's points stray from their middle distance a median
    # 0.75 to 0.81 pt 0.4 in apart and 0.61 to 0.63 pt 0.1 in apart. Moved by `@stipple_wobble`.
    test "draws stipple dots as steadily as ggsketch's" do
      for {gap, expected} <- [{28.8, 0.78}, {7.2, 0.62}] do
        dots =
          fill(
            Sketch.restyle(
              %Sketch{roughness: 2, fill_style: :stipple, hachure_gap: gap},
              [@square],
              @size
            )
          )

        stray =
          median(
            Enum.flat_map(dots, fn dot ->
              ring = Enum.drop(dot.points, -1)
              centre = mean(ring)
              radii = Enum.map(ring, fn point -> distance(point, centre) end)
              middle = median(radii)
              Enum.map(radii, fn radius -> abs(radius - middle) end)
            end)
          )

        assert_in_delta stray, expected, 0.1
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" pencil-shade probes,
    # level, 0.1 in apart: the hatching's lines and lines 18.3 degrees steeper 1.75 gaps apart,
    # 40 and 29 in a 4 in square, 60 and 36 in a 2 by 6 in one, each drawn twice between the same
    # ends.
    test "pencil-shades with ggsketch's lines, each stroked twice" do
      tall = %Rectangle{xmin: 288.0, xmax: 432.0, ymin: 72.0, ymax: 504.0, fill: "#FF0000"}

      diagonal = %{@pencil | hachure_angle: 45}

      for {sketch, shape, count} <- [
            {@pencil, @square, 138},
            {@pencil, tall, 192},
            {diagonal, @square, 2 * (56 + 32)}
          ] do
        strokes = fill(Sketch.restyle(sketch, [shape], @size))

        assert length(strokes) == count

        for [first, second] <- Enum.chunk_every(strokes, 2) do
          assert hd(first.points) == hd(second.points)
          assert List.last(first.points) == List.last(second.points)
          refute first.points == second.points
          assert first.stroke_width == @pencil.fill_weight
        end
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" pencil-shade probes: a
    # point every 7.2 to 7.5 pt along a stroke, whatever the gap.
    test "draws a stroke's points about 0.1 in apart, and one at least between its ends" do
      strokes = fill(Sketch.restyle(%{@pencil | hachure_angle: 45}, [@square], @size))

      assert Enum.any?(strokes, fn stroke ->
               distance(hd(stroke.points), List.last(stroke.points)) < 14.4
             end)

      for stroke <- strokes do
        length = distance(hd(stroke.points), List.last(stroke.points))
        assert length(stroke.points) == max(2, ceil(length / 7.2)) + 1
      end
    end

    # A U, its left arm 10 pt wide and its right 280: its level lines above its notch cross both
    # arms, and each is drawn on its own. At 45 degrees, each stroke lies along its line turned
    # about the line's middle.
    test "turns each pencil line about its middle, on the run of the shape it lies on" do
      lopsided = [
        {0.0, 0.0},
        {300.0, 0.0},
        {300.0, 200.0},
        {20.0, 200.0},
        {20.0, 60.0},
        {10.0, 60.0},
        {10.0, 200.0},
        {0.0, 200.0}
      ]

      lines = Hachure.lines([lopsided], 10.0, 0)
      shape = %Polygon{points: lopsided, fill: "#FF0000"}
      strokes = fill(Sketch.restyle(%{@pencil | hachure_gap: 10.0}, [shape], @size))

      assert Enum.count(lines, fn {_from, {to_x, _y}} -> to_x <= 10.0 end) > 10

      Enum.zip_with(lines, Enum.chunk_every(strokes, 2), fn {from, to}, [stroke, _again] ->
        {middle_x, middle_y} = toward(from, to, distance(from, to) / 2)
        {low, high} = stroke.points |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
        assert low <= middle_x and middle_x <= high
        assert_in_delta elem(hd(stroke.points), 1), middle_y, 1.0e-9
      end)

      rings = [corners(@square)]

      lines =
        Hachure.lines(rings, 7.2, 45) ++ Hachure.lines(rings, 1.75 * 7.2, 45 + 18.3)

      strokes = fill(Sketch.restyle(%{@pencil | hachure_angle: 45}, [@square], @size))

      Enum.zip_with(lines, Enum.chunk_every(strokes, 2), fn {from, to}, [stroke, _again] ->
        middle = toward(from, to, distance(from, to) / 2)
        assert off_chord(middle, hd(stroke.points), List.last(stroke.points)) < 1.0e-6
      end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" pencil-shade probes:
    # level lines stay level; the steeper ones lie 18.3 degrees up, 2.2 either way (a standard
    # deviation); at 45 degrees the first lines stray 3.75 either way.
    test "turns each line by its slope, so a level one stays level" do
      angles =
        for seed <- 1..5,
            stroke <- fill(Sketch.restyle(%{@pencil | seed: seed}, [@square], @size)),
            do: slope(stroke.points)

      {level, steeper} = Enum.split_with(angles, fn angle -> abs(angle) < 8 end)

      assert length(level) == 400
      assert Enum.all?(level, fn angle -> abs(angle) < 1.0e-9 end)
      assert_in_delta average(steeper), 18.3, 0.5
      assert_in_delta spread(steeper), 2.2, 0.5

      diagonal =
        for seed <- 1..5,
            stroke <-
              fill(Sketch.restyle(%{@pencil | seed: seed, hachure_angle: 45}, [@square], @size)),
            slope(stroke.points) < 55.5,
            do: slope(stroke.points) - 45

      assert_in_delta spread(diagonal), 3.75, 0.75

      upright =
        for seed <- 1..5,
            stroke <-
              fill(Sketch.restyle(%{@pencil | seed: seed, hachure_angle: 90}, [@square], @size)),
            slope(stroke.points) < 100,
            do: slope(stroke.points)

      assert length(upright) == 400
      assert Enum.all?(upright, fn angle -> abs(angle - 90) < 1.0e-9 end)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" pencil-shade probes:
    # each end cut back by up to 18% of the line, 9% the median; ggsketch's turned and bowed
    # strokes run past the outline, gig_sketch's stay inside it (the plan's decision S5).
    test "cuts each line to the shape, its ends back by up to 18%, and bows it inside" do
      trims =
        for seed <- 1..5,
            stroke <- fill(Sketch.restyle(%{@pencil | seed: seed}, [@square], @size)),
            slope(stroke.points) == 0.0,
            {x, _y} <- [hd(stroke.points), List.last(stroke.points)],
            do: min(x - 216.0, 504.0 - x) / 288.0

      assert Enum.all?(trims, fn trim -> trim >= 0 and trim <= 0.18 + 1.0e-9 end)
      assert_in_delta median(trims), 0.09, 0.02

      for angle <- [30, 45, 72],
          stroke <-
            fill(
              Sketch.restyle(
                %{@pencil | hachure_angle: angle, hachure_gap: 28.8},
                [@square],
                @size
              )
            ),
          {x, y} <- stroke.points do
        assert x >= 216.0 - 1.0e-9 and x <= 504.0 + 1.0e-9
        assert y >= 144.0 - 1.0e-9 and y <= 432.0 + 1.0e-9
      end

      # Level and upright lines 7.2 pt apart from the box's corner: the first level one lies along
      # the square's foot, the first upright one along its left side.
      for seed <- 1..5,
          angle <- [0, 90],
          stroke <-
            fill(Sketch.restyle(%{@pencil | seed: seed, hachure_angle: angle}, [@square], @size)),
          {x, y} <- stroke.points do
        assert x >= 216.0 - 1.0e-9 and x <= 504.0 + 1.0e-9
        assert y >= 144.0 - 1.0e-9 and y <= 432.0 + 1.0e-9
      end

      # Its foot half a point below the first level line, which bows down past it unless turned.
      low = %{@square | ymin: 143.5}

      for seed <- 1..10,
          stroke <- fill(Sketch.restyle(%{@pencil | seed: seed}, [low], @size)),
          {_x, y} <- stroke.points,
          do: assert(y >= 143.5 - 1.0e-9)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" pencil-shade probes: a
    # stroke bows out from the line between its ends a median 0.068 pt times the root of its
    # length at a roughness of 1, as much times the roughness above that, 0.8 of it below 0.8, at
    # any angle.
    # Moved by `@pencil_bow` and `@pencil_least_roughness`.
    test "bows each stroke as ggsketch's do" do
      for {angle, roughness, expected} <- [
            {0, 0, 0.8 * 0.068},
            {0, 1, 0.068},
            {0, 2, 2 * 0.068},
            {45, 1, 0.068}
          ] do
        sketch = %{@pencil | roughness: roughness, hachure_angle: angle}

        bows =
          for seed <- 1..5,
              stroke <- fill(Sketch.restyle(%{sketch | seed: seed}, [@square], @size)) do
            {from, to} = {hd(stroke.points), List.last(stroke.points)}

            bow =
              stroke.points |> Enum.map(fn point -> off_chord(point, from, to) end) |> Enum.max()

            bow / :math.sqrt(distance(from, to))
          end

        assert_in_delta median(bows), expected, 0.15 * expected
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes, an 8 by 6 in
    # square zigzagged 0.4 in apart at 0°: a hachure line's points stray from the straight line
    # between its ends a median 0.75 pt at roughness 1 and 1.49 pt at 2, a third of an outline's
    # wobble. One seed of ggsketch's against six of ours, so the bar is wide. Moved by
    # `@line_wobble`, and by `GigSketch.Rough`'s reaches.
    test "scribbles one stroke there and back along the hachure lines" do
      [stroke] = fill(Sketch.restyle(@scribble, [@square], @size))
      levels = [@corners] |> Hachure.lines(28.8, 0) |> Enum.map(fn {{_x, y}, _to} -> y end)
      lines = stroke.points |> turns() |> Enum.chunk_every(2)

      assert length(lines) == length(levels)

      lines
      |> Enum.zip(levels)
      |> Enum.with_index()
      |> Enum.each(fn {{[{from_x, from_y}, {to_x, to_y}], level}, index} ->
        assert_in_delta (from_y + to_y) / 2, level, 6.0
        assert abs(to_x - from_x) > 288 - 28.8
        assert to_x > from_x == (rem(index, 2) == 0)
      end)
    end

    test "draws a scribble's points 0.1 in apart at most, and only inside the shape" do
      for angle <- [0, 30, 45, 90], gap <- [7.2, 28.8], seed <- 1..3 do
        sketch = %{@scribble | hachure_angle: angle, hachure_gap: gap, seed: seed}
        [stroke] = fill(Sketch.restyle(sketch, [@square], @size))

        for [from, to] <- Enum.chunk_every(stroke.points, 2, 1, :discard) do
          assert distance(from, to) <= 7.2 + 1.0e-9
          assert Hachure.inside?([@corners], {from, to}, :evenodd)
        end
      end
    end

    test "breaks a scribble where a join would leave the shape" do
      strokes = fill(Sketch.restyle(%{@scribble | hachure_gap: 20.0}, [@u], @size))

      assert length(strokes) > 1

      for line <- strokes, [from, to] <- Enum.chunk_every(line.points, 2, 1, :discard) do
        assert Hachure.inside?([@u.points], {from, to}, :evenodd)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" scribble probes: each
    # level or upright line 0.1 in apart is turned by a standard deviation of 0.41 to 0.47 degrees
    # and its middle shifted by 1.05 to 1.31 pt, the same at a roughness of 0 or 1, 1.2 times that
    # at 2 and twice at 4. Moved by `@scribble_shift`, `@scribble_turn` and the roughness's weight.
    test "shifts and turns each scribble line as ggsketch's, more at a rougher sketch" do
      for angle <- [0, 45, 90] do
        stray = fn roughness, seed ->
          sketch = %{
            @scribble
            | hachure_gap: 7.2,
              hachure_angle: angle,
              roughness: roughness,
              seed: seed
          }

          [stroke] = fill(Sketch.restyle(sketch, [@square], @size))

          Enum.zip_with(
            Enum.chunk_every(turns(stroke.points), 2),
            Hachure.lines([@corners], 7.2, angle),
            fn [from, to], hachure -> strayed({from, to}, hachure) end
          )
        end

        lines = Enum.flat_map(1..5, fn seed -> stray.(1, seed) end)
        assert_in_delta spread(Enum.map(lines, fn {turn, _shift} -> turn end)), 0.5, 0.1
        assert_in_delta spread(Enum.map(lines, fn {_turn, shift} -> shift end)), 1.3, 0.2

        for seed <- 1..3 do
          steady = stray.(1, seed)
          assert stray.(0, seed) == steady

          for {roughness, growth} <- [{2, 1.2}, {4, 2.0}],
              {{turn, shift}, {rough_turn, rough_shift}} <-
                Enum.zip(steady, stray.(roughness, seed)),
              abs(turn) > 1.0e-6 and abs(rough_turn) > 1.0e-6 do
            assert_in_delta rough_turn / turn, growth, 1.0e-6

            assert_in_delta rough_shift / cos(rough_turn) / (shift / cos(turn)), growth, 1.0e-6
          end
        end
      end
    end

    test "turns a scribble line on the run of the shape its middle lies on, as long as the line" do
      lopsided = [
        {0.0, 0.0},
        {300.0, 0.0},
        {300.0, 200.0},
        {20.0, 200.0},
        {20.0, 60.0},
        {10.0, 60.0},
        {10.0, 200.0},
        {0.0, 200.0}
      ]

      hachures = Hachure.lines([lopsided], 10.0, 0)
      shape = %Polygon{points: lopsided, fill: "#FF0000"}

      for seed <- 1..3 do
        lines =
          %{@scribble | hachure_gap: 10.0, seed: seed}
          |> Sketch.restyle([shape], @size)
          |> fill()
          |> Enum.flat_map(fn stroke -> Enum.chunk_every(turns(stroke.points), 2) end)

        narrow = fn line -> Enum.all?(line, fn {x, _y} -> x <= 10.0 end) end

        assert Enum.count(lines, narrow) ==
                 Enum.count(hachures, fn {_from, {x, _y}} -> x <= 10.0 end)

        for [{_from_x, from_y}, {_to_x, to_y}] <- lines,
            (from_y + to_y) / 2 > 70 and (from_y + to_y) / 2 < 190 do
          assert from_y != to_y
        end
      end
    end

    test "draws a short scribble line's ends back by a quarter of it at most" do
      thin = %{@square | xmax: 236.0}

      ends =
        for seed <- 1..10,
            [stroke] = fill(Sketch.restyle(%{@scribble | seed: seed}, [thin], @size)),
            [{from_x, _from_y}, {to_x, _to_y}] <- Enum.chunk_every(turns(stroke.points), 2),
            x <- [from_x, to_x] do
          min(x - 216, 236 - x)
        end

      assert Enum.all?(ends, fn back -> back >= -1.0e-9 and back <= 5 + 1.0e-9 end)
      assert Enum.max(ends) > 4.5
    end

    test "draws as few points as keep a scribble's 0.1 in apart" do
      for gap <- [5.0, 28.8], angle <- [0, 45] do
        sketch = %{@scribble | hachure_gap: gap, hachure_angle: angle}
        [stroke] = fill(Sketch.restyle(sketch, [@square], @size))

        expected =
          stroke.points
          |> turns()
          |> Enum.chunk_every(2, 1, :discard)
          |> Enum.sum_by(fn [from, to] -> ceil(distance(from, to) / 7.2) end)

        assert length(stroke.points) == expected + 1
      end
    end

    # Golden: as above, its ends past the outline by 0.12 to 0.17 of the gap either way (a
    # standard deviation); kept inside, ours are drawn back from it by up to half the gap.
    test "draws each scribble line's ends back from the outline by up to half the gap" do
      ends =
        for seed <- 1..5,
            [stroke] = fill(Sketch.restyle(%{@scribble | seed: seed}, [@square], @size)),
            [{from_x, _from_y}, {to_x, _to_y}] <- Enum.chunk_every(turns(stroke.points), 2),
            x <- [from_x, to_x] do
          min(x - 216, 504 - x)
        end

      assert Enum.all?(ends, fn back -> back >= -1.0e-9 and back <= 14.4 + 1.0e-9 end)
      assert_in_delta average(ends), 7.2, 1.5
      assert_in_delta spread(ends), 14.4 / :math.sqrt(12), 1.0
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" watercolour probes: six
    # washes at 0.13 opacity, then specks at 0.18, whatever the roughness, gap or angle.
    test "washes a fill six times and then specks it, in the fill's colour" do
      for {opacity, roughness, angle} <- [{1.0, 1, 45}, {0.5, 4, 0}] do
        sketch = %{@water | roughness: roughness, hachure_angle: angle}
        shape = %{@square | fill_opacity: opacity, color: :none}
        {washes, specks} = Enum.split(Sketch.restyle(sketch, [shape], @size), 6)

        for wash <- washes do
          assert %Path{fill: "#FF0000", color: :none} = wash
          assert_in_delta wash.fill_opacity, 0.13 * opacity, 1.0e-12
        end

        assert specks != []

        for speck <- specks do
          assert %Circle{fill: "#FF0000", color: :none} = speck
          assert_in_delta speck.fill_opacity, 0.18 * opacity, 1.0e-12
        end
      end

      unlined = %{@square | color: :none}

      assert Sketch.restyle(%{@water | roughness: 4, hachure_gap: 7.2}, [unlined], @size) ==
               Sketch.restyle(@water, [unlined], @size)
    end

    # Golden: as above, each wash the shape scaled about the mean of its corners, from 1.05 down
    # to 0.72 evenly, each corner then moved along each axis by a uniform amount up to 0.02 of the
    # box's diagonal either way (a standard deviation of 0.0104 to 0.0113 of it).
    test "scales each wash about the shape's middle, its corners moved a little" do
      diagonal = distance({216.0, 144.0}, {504.0, 432.0})

      moved =
        for seed <- 1..5,
            {wash, index} <-
              Enum.with_index(
                Enum.take(Sketch.restyle(%{@water | seed: seed}, [@square], @size), 6)
              ),
            index >= 2,
            scale = 1.05 - index * 0.066,
            {x, y} <- @corners,
            expected = {360 + scale * (x - 360), 288 + scale * (y - 288)},
            {near_x, near_y} =
              wash.rings
              |> Enum.concat()
              |> Enum.min_by(fn place -> distance(place, expected) end),
            off <- [near_x - elem(expected, 0), near_y - elem(expected, 1)] do
          off / diagonal
        end

      assert Enum.all?(moved, fn off -> abs(off) <= 0.02 + 1.0e-12 end)
      assert_in_delta spread(moved), 0.02 / :math.sqrt(3), 0.0015
      assert_in_delta average(moved), 0.0, 0.003
    end

    # Golden: as above. A right triangle's corners' mean is not its box's middle, nor is it
    # symmetric about it; the inner washes, which the cut leaves whole, show the scale's centre.
    test "scales each wash about the mean of the shape's corners, not its box's middle" do
      corners = [{144.0, 72.0}, {576.0, 72.0}, {144.0, 504.0}]
      triangle = %Polygon{points: corners, fill: "#FF0000", color: :none}
      reach = 0.02 * distance({144.0, 72.0}, {576.0, 504.0})

      for seed <- 1..3,
          {wash, index} <-
            Enum.with_index(
              Enum.take(Sketch.restyle(%{@water | seed: seed}, [triangle], @size), 6)
            ),
          index >= 3 do
        scale = 1.05 - index * 0.066
        drawn = Enum.concat(wash.rings)

        for {x, y} <- corners do
          expected = {288 + scale * (x - 288), 216 + scale * (y - 216)}
          {near_x, near_y} = Enum.min_by(drawn, fn place -> distance(place, expected) end)
          assert abs(near_x - elem(expected, 0)) <= reach + 1.0e-9
          assert abs(near_y - elem(expected, 1)) <= reach + 1.0e-9
        end
      end
    end

    test "washes nothing into a shape of no size" do
      dot = %Rectangle{xmin: 5.0, xmax: 5.0, ymin: 1.0, ymax: 1.0, fill: "#FF0000"}

      assert @water
             |> Sketch.restyle([dot], @size)
             |> Enum.all?(fn line -> line.color == "#000000" end)
    end

    test "cuts each wash to the shape, clear of a notch and a hole" do
      hole = [{288.0, 216.0}, {432.0, 216.0}, {432.0, 360.0}, {288.0, 360.0}]
      ringed = %Path{rings: [@corners, hole], fill: "#FF0000", color: :none}
      notched = %{@u | color: :none}

      for {shape, rings} <- [{ringed, [@corners, hole]}, {notched, [@u.points]}],
          seed <- 1..3,
          wash <- Enum.take(Sketch.restyle(%{@water | seed: seed}, [shape], @size), 6) do
        assert wash.rings != []
        drawn = Hachure.area(wash.rings, :evenodd)
        assert drawn > 0

        assert_in_delta Hachure.area(
                          Hachure.overlap(wash.rings, :evenodd, rings, :evenodd),
                          :evenodd
                        ),
                        drawn,
                        1.0e-6 * drawn
      end

      [outer | _washes] = Sketch.restyle(@water, [%{@square | color: :none}], @size)
      assert_in_delta Hachure.area(outer.rings, :evenodd), 288.0 * 288.0, 288.0 * 288.0 * 0.03
    end

    # Golden: as above, ⌊480 × area / diagonal²⌋ places uniformly over the box (240 on a square of
    # any size, 112 on the 8 × 2 in box), those inside the shape kept, each a circle of a uniform
    # radius from 0.003 to 0.008 of the diagonal.
    test "specks as ggsketch does, each speck wholly inside the shape" do
      wide = %Rectangle{
        xmin: 72.0,
        xmax: 648.0,
        ymin: 216.0,
        ymax: 360.0,
        fill: "#FF0000",
        color: :none
      }

      for {shape, most} <- [{%{@square | color: :none}, 240}, {wide, 112}] do
        rings = [corners(shape)]
        diagonal = distance({shape.xmin, shape.ymin}, {shape.xmax, shape.ymax})

        specks =
          for seed <- 1..5,
              speck <- Enum.drop(Sketch.restyle(%{@water | seed: seed}, [shape], @size), 6) do
            assert Hachure.clear?(rings, {speck.x, speck.y}, speck.radius, :evenodd)
            speck
          end

        assert length(specks) <= 5 * most and length(specks) >= 5 * most * 0.93

        radii = Enum.map(specks, fn speck -> speck.radius / diagonal end)
        assert Enum.all?(radii, fn radius -> radius >= 0.003 and radius <= 0.008 end)
        assert_in_delta median(radii), 0.0055, 0.0003

        assert_in_delta spread(Enum.map(specks, fn speck -> speck.x end)) /
                          (shape.xmax - shape.xmin),
                        1 / :math.sqrt(12),
                        0.02
      end

      triangle = %Polygon{
        points: [{144.0, 72.0}, {576.0, 72.0}, {144.0, 504.0}],
        fill: "#FF0000",
        color: :none
      }

      specks = Enum.drop(Sketch.restyle(@water, [triangle], @size), 6)
      assert length(specks) > 40 and length(specks) < 80
    end

    test "draws hachure lines as steadily as ggsketch's" do
      square = %Rectangle{xmin: 72.0, xmax: 648.0, ymin: 72.0, ymax: 504.0, fill: "#FF0000"}

      for style <- [:hachure, :zigzag], {roughness, expected} <- [{1, 0.75}, {2, 1.49}] do
        stray =
          median(
            for seed <- 1..6,
                line <-
                  fill(
                    Sketch.restyle(
                      %Sketch{
                        roughness: roughness,
                        fill_style: style,
                        hachure_angle: 0,
                        hachure_gap: 28.8,
                        seed: seed
                      },
                      [square],
                      @size
                    )
                  ),
                distance(hd(line.points), List.last(line.points)) > 100,
                point <- line.points,
                do: off_chord(point, hd(line.points), List.last(line.points))
          )

        assert_in_delta stray, expected, expected / 3
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes, an 8 by 6 in
    # square at roughness 2: a dot's points stray from their middle distance a median 0.77 pt, a
    # dash's off its line 0.25 pt, far steadier than a hachure line. Moved by `@dot_wobble` and
    # `@dash_wobble`, and by `GigSketch.Rough`'s reaches.
    test "draws dots and dashes as steadily as ggsketch's" do
      square = %Rectangle{xmin: 72.0, xmax: 648.0, ymin: 72.0, ymax: 504.0, fill: "#FF0000"}

      dots =
        fill(
          Sketch.restyle(
            %Sketch{roughness: 2, fill_style: :dots, hachure_angle: 0},
            [square],
            @size
          )
        )

      dot_stray =
        median(
          Enum.flat_map(dots, fn dot ->
            centre = mean(dot.points)
            radii = Enum.map(dot.points, fn point -> distance(point, centre) end)
            middle = median(radii)
            Enum.map(radii, fn radius -> abs(radius - middle) end)
          end)
        )

      assert_in_delta dot_stray, 0.77, 0.15

      dashes =
        fill(
          Sketch.restyle(
            %Sketch{roughness: 2, fill_style: :dashed, hachure_angle: 0},
            [square],
            @size
          )
        )

      dash_stray =
        median(
          Enum.flat_map(dashes, fn dash ->
            {_x, y} = hd(dash.points)
            Enum.map(dash.points, fn {_x, other_y} -> abs(other_y - y) end)
          end)
        )

      assert_in_delta dash_stray, 0.25, 0.08
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes: each hachure
    # line, and a join from each one's end to the next one's start, in no order that shows.
    test "zigzags: each hachure line, and a join from its end to the next one's start" do
      sketch = %Sketch{roughness: 0, fill_style: :zigzag, hachure_angle: 0}

      strokes =
        sketch
        |> Sketch.restyle([@square], @size)
        |> fill()
        |> Enum.map(fn line -> line.points end)

      lines = Hachure.lines([@corners], 28.8, 0)

      joins =
        Enum.zip_with(lines, tl(lines), fn {_from, to}, {next, _next_to} -> [to, next] end)

      assert Enum.sort(strokes) ==
               Enum.sort(Enum.map(lines, fn {from, to} -> [from, to] end) ++ joins)
    end

    # ggsketch joins the lines in order whatever the shape, so on a U its joins cross the notch;
    # gig_sketch's are drawn only where they stay inside (the plan's "Group 2"). Golden, worked
    # out from the U: the three joins below the notch and the one along its floor, moved only by
    # the hachure's levels or what counts as inside.
    test "zigzags with no join across a notch" do
      sketch = %Sketch{roughness: 0, fill_style: :zigzag, hachure_angle: 0, hachure_gap: 20.0}
      strokes = fill(Sketch.restyle(sketch, [@u], @size))
      lines = Hachure.lines([@u.points], 20.0, 0)

      hachures = Enum.map(lines, fn {from, to} -> [from, to] end)

      joins =
        strokes
        |> Enum.map(fn line -> line.points end)
        |> Enum.reject(fn points -> points in hachures end)

      assert Enum.sort(joins) ==
               Enum.sort([
                 [{300.0, 0.0}, {0.0, 20.0}],
                 [{300.0, 20.0}, {0.0, 40.0}],
                 [{300.0, 40.0}, {0.0, 60.0}],
                 [{100.0, 60.0}, {200.0, 60.0}]
               ])
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the plan's "Group 2" probes: one stroke
    # through the hachure lines, every other one turned round.
    test "draws a zigzag line as one stroke there and back through the hachure lines" do
      sketch = %Sketch{roughness: 0, fill_style: :zigzag_line, hachure_angle: 0}
      [stroke] = fill(Sketch.restyle(sketch, [@square], @size))

      expected =
        [@corners]
        |> Hachure.lines(28.8, 0)
        |> Enum.with_index()
        |> Enum.flat_map(fn
          {{from, to}, index} when rem(index, 2) == 0 -> [from, to]
          {{from, to}, _odd} -> [to, from]
        end)

      assert stroke.points == expected
    end

    test "breaks a zigzag line where it would leave the shape" do
      sketch = %Sketch{
        roughness: 0,
        fill_style: :zigzag_line,
        hachure_angle: 0,
        hachure_gap: 20.0
      }

      strokes = fill(Sketch.restyle(sketch, [@u], @size))
      points = Enum.flat_map(strokes, fn line -> line.points end)

      assert length(strokes) > 1
      assert length(points) == 2 * length(Hachure.lines([@u.points], 20.0, 0))

      for line <- strokes, [from, to] <- Enum.chunk_every(line.points, 2, 1, :discard) do
        assert Hachure.inside?([@u.points], {from, to}, :evenodd)
      end
    end

    test "draws a zigzag's strokes rough at a roughness above 0" do
      for style <- [:zigzag, :zigzag_line] do
        straight =
          fill(Sketch.restyle(%Sketch{roughness: 0, fill_style: style}, [@square], @size))

        rough = fill(Sketch.restyle(%Sketch{fill_style: style}, [@square], @size))

        assert length(rough) == length(straight)

        assert Enum.sum_by(rough, fn line -> length(line.points) end) >
                 2 * Enum.sum_by(straight, fn line -> length(line.points) end)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), look6/f.R: element_sketch_rect()'s fill is
    # the rectangle itself, with no outline, under the strokes drawn round it.
    test "fills flat to the shape's own edges, under its strokes" do
      square = %{@square | color: "#0000FF", fill_opacity: 0.5}
      sketch = %Sketch{fill_style: :flat, roughness: 3}
      [fill, first, second] = Sketch.restyle(sketch, [square], @size)

      assert fill == %Polygon{
               points: @corners,
               fill: "#FF0000",
               fill_opacity: 0.5,
               color: :none
             }

      assert [%Line{color: "#0000FF"}, %Line{color: "#0000FF"}] = [first, second]
      refute first.points == second.points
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

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe1.R: a circle's or an ellipse's solid
    # fill is its first loop, under its passes' loops in its outline colour. Its hachure lies
    # inside it, and with no colour it has no outline, as every sketched shape's.
    test "draws an oval as its passes' loops over its fill, hatched inside it or solid" do
      oval = %Oval{x: 300.0, y: 200.0, radius_x: 150.0, radius_y: 60.0, fill: "#FF0000"}
      inside? = fn {x, y} -> ((x - 300) / 150) ** 2 + ((y - 200) / 60) ** 2 < 1.001 end

      drawn = Sketch.restyle(%Sketch{roughness: 0, bowing: 0, hachure_gap: 18.0}, [oval], @size)
      {hachure, loops} = Enum.split_while(drawn, fn line -> line.color == "#FF0000" end)

      # The ring the hachure fills, the sketch's own: 64 places round the ellipse from its right.
      # R's hachure ends wander about 6 pt even at roughness 0 (probe5.R), too far to see its ring.
      places =
        Enum.map(0..63, fn step ->
          angle = 2 * :math.pi() * step / 64
          {300 + 150 * :math.cos(angle), 200 + 60 * :math.sin(angle)}
        end)

      assert Enum.map(hachure, fn line -> List.to_tuple(line.points) end) ==
               Hachure.lines([places], 18.0, 45)

      assert Enum.all?(hachure, fn line -> Enum.all?(line.points, inside?) end)
      assert [%Line{color: "#000000"}, %Line{color: "#000000"}] = loops

      assert [%Polygon{fill: "#FF0000", color: :none} = fill, first, _second] =
               Sketch.restyle(%Sketch{fill_style: :solid}, [oval], @size)

      assert fill.points == first.points

      assert Sketch.restyle(%Sketch{}, [%{oval | fill: :none, color: :none}], @size) == []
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

  defp fill(drawn), do: Enum.filter(drawn, fn line -> line.color == "#FF0000" end)

  # A rectangle's outline with its corners rounded as ggsketch rounds them, a place where two
  # corners meet given once.
  defp rounded_ring(rectangle, share) do
    {across, up} =
      {share * (rectangle.xmax - rectangle.xmin) / 2,
       share * (rectangle.ymax - rectangle.ymin) / 2}

    places =
      for {{centre_x, centre_y}, start} <- [
            {{rectangle.xmax - across, rectangle.ymin + up}, -90},
            {{rectangle.xmax - across, rectangle.ymax - up}, 0},
            {{rectangle.xmin + across, rectangle.ymax - up}, 90},
            {{rectangle.xmin + across, rectangle.ymin + up}, 180}
          ],
          degrees <- [0, 18, 36, 54, 72, 90],
          angle = (start + degrees) * :math.pi() / 180,
          do: {centre_x + across * :math.cos(angle), centre_y + up * :math.sin(angle)}

    places
    |> Enum.chunk_every(2, 1, [hd(places)])
    |> Enum.reject(fn [place, next] -> distance(place, next) < 1.0e-6 end)
    |> Enum.map(fn [place, _next] -> place end)
  end

  # Whether a place lies on a ring's outline, within a millionth of a point.
  defp on_ring?({x, y}, ring) do
    ring
    |> Enum.zip(tl(ring) ++ [hd(ring)])
    |> Enum.any?(fn {{from_x, from_y}, {to_x, to_y}} ->
      {run_x, run_y} = {to_x - from_x, to_y - from_y}
      share = ((x - from_x) * run_x + (y - from_y) * run_y) / (run_x * run_x + run_y * run_y)
      share = share |> max(0.0) |> min(1.0)
      distance({x, y}, {from_x + share * run_x, from_y + share * run_y}) < 1.0e-6
    end)
  end

  defp assert_points(points, expected) do
    assert length(points) == length(expected)

    Enum.zip_with(points, expected, fn {x, y}, {expected_x, expected_y} ->
      assert_in_delta x, expected_x, 1.0e-9
      assert_in_delta y, expected_y, 1.0e-9
    end)
  end

  defp dot_centre(dot), do: mean(Enum.drop(dot.points, -1))

  # A stroke's corners: its ends, and every point where it turns.
  defp turns(points) do
    middle =
      points
      |> Enum.chunk_every(3, 1, :discard)
      |> Enum.filter(fn [{before_x, before_y}, {x, y}, {next_x, next_y}] ->
        abs((x - before_x) * (next_y - y) - (y - before_y) * (next_x - x)) >
          1.0e-6 * distance({before_x, before_y}, {x, y}) * distance({x, y}, {next_x, next_y})
      end)
      |> Enum.map(fn [_before, corner, _next] -> corner end)

    [hd(points)] ++ middle ++ [List.last(points)]
  end

  # How far a drawn line strays from its hachure line: its turn in degrees, either way, and the
  # hachure line's middle's distance from it, either side, whichever way it is drawn.
  defp strayed({from, to}, {{start_x, start_y} = start, {finish_x, finish_y} = finish}) do
    {{from_x, from_y}, {to_x, to_y}} =
      if (elem(to, 0) - elem(from, 0)) * (finish_x - start_x) +
           (elem(to, 1) - elem(from, 1)) * (finish_y - start_y) >= 0,
         do: {from, to},
         else: {to, from}

    {middle_x, middle_y} = toward(start, finish, distance(start, finish) / 2)

    turn =
      :math.atan2(
        (finish_x - start_x) * (to_y - from_y) - (finish_y - start_y) * (to_x - from_x),
        (finish_x - start_x) * (to_x - from_x) + (finish_y - start_y) * (to_y - from_y)
      ) * 180 / :math.pi()

    shift =
      ((to_x - from_x) * (from_y - middle_y) - (to_y - from_y) * (from_x - middle_x)) /
        distance({from_x, from_y}, {to_x, to_y})

    {turn, shift}
  end

  defp cos(degrees), do: :math.cos(degrees * :math.pi() / 180)

  # A stroke's angle in degrees, from its first point to its last.
  defp slope(points) do
    {{from_x, from_y}, {to_x, to_y}} = {hd(points), List.last(points)}
    :math.atan2(to_y - from_y, to_x - from_x) * 180 / :math.pi()
  end

  defp average(values), do: Enum.sum(values) / length(values)

  defp spread(values) do
    middle = average(values)
    :math.sqrt(Enum.sum_by(values, fn value -> (value - middle) ** 2 end) / length(values))
  end

  defp mean(points) do
    count = length(points)

    {Enum.sum_by(points, fn {x, _y} -> x end) / count,
     Enum.sum_by(points, fn {_x, y} -> y end) / count}
  end

  defp median(values) do
    sorted = Enum.sort(values)
    Enum.at(sorted, div(length(sorted), 2))
  end

  defp corners(%Rectangle{xmin: xmin, xmax: xmax, ymin: ymin, ymax: ymax}),
    do: [{xmin, ymin}, {xmax, ymin}, {xmax, ymax}, {xmin, ymax}]

  # The place `along` points from `from` toward `to`.
  defp toward({from_x, from_y} = from, {to_x, to_y} = to, along) do
    share = along / distance(from, to)
    {from_x + share * (to_x - from_x), from_y + share * (to_y - from_y)}
  end

  # How far a place lies from the straight line through two others.
  defp off_chord({x, y}, {from_x, from_y} = from, {to_x, to_y} = to),
    do: abs((to_x - from_x) * (from_y - y) - (from_x - x) * (to_y - from_y)) / distance(from, to)

  defp distance({x, y}, {other_x, other_y}),
    do: :math.sqrt((x - other_x) ** 2 + (y - other_y) ** 2)
end

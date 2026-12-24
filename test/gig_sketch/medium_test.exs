defmodule GigSketch.MediumTest do
  use ExUnit.Case, async: true

  import GigSketchTest.Snapshot

  alias Giggly.Drawing.{Circle, Line, Polygon, Segment}
  alias Giggly.Geom.Mark
  alias Giggly.Plot
  alias GigSketch.{Medium, Rough, Sketch}

  # Lines drawn in a medium but the pen (`GigSketch.Medium`). Goldens are ggsketch 2.0.0's (ggplot2
  # 4.0.3, R 4.6.1), shape.R, corner.R and limit.R, measured from its drawings; only a new ggsketch
  # moves them. Spray, which is dots, is spray_test.exs's.

  @size {720.0, 576.0}
  @line %Line{
    points: [{0.0, 0.0}, {576.0, 0.0}],
    color: "#123456",
    opacity: 1.0,
    stroke_width: 1.0
  }
  # Each medium's opacities, lowest ribbon first; its least and greatest width over 40 seeds of an
  # 8 in level line at roughness 0, in widths of the line, at its three points nearest each end and at
  # the eight in its middle, chalk's without its dust.
  @media [
    {:ink, [1.0], {0.74, 0.87}, {1.32, 1.71}},
    {:fountain_pen, [1.0], {0.61, 0.77}, {1.01, 1.39}},
    {:ballpoint, [0.81], {0.61, 0.69}, {0.61, 0.69}},
    {:brush, [1.0], {0.0, 0.08}, {1.87, 3.81}},
    {:pencil, [0.25, 0.25, 0.25], {0.34, 0.57}, {0.62, 1.11}},
    {:charcoal, [0.25, 0.25], {0.82, 1.91}, {1.84, 4.71}},
    {:pastel, [0.16, 0.16, 0.16], {0.79, 2.22}, {1.44, 4.39}},
    {:chalk, [0.024, 0.3, 0.3], {1.0, 3.39}, {1.0, 3.41}},
    {:marker, [0.25, 0.25], {2.47, 2.73}, {2.47, 2.73}},
    {:highlighter, [0.12], {4.08, 4.32}, {4.08, 4.33}},
    {:crayon, [0.36, 0.36], {0.65, 1.35}, {1.19, 2.67}}
  ]
  @square_ended [:chalk, :marker, :highlighter]

  defp draw(shape, medium, sketch \\ []),
    do: Sketch.restyle(struct!(%Sketch{medium: medium, roughness: 0}, sketch), [shape], @size)

  # A ribbon's two sides, end to end, from its `count` points either side and its tips' between.
  defp sides(%Polygon{points: points}, count) do
    tip = div(length(points) - 2 * count, 2)
    left = Enum.take(points, count)
    right = points |> Enum.slice(count + tip, count) |> Enum.reverse()
    {left, right}
  end

  defp widths(ribbon, count) do
    {left, right} = sides(ribbon, count)
    Enum.zip_with(left, right, &distance/2)
  end

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)

  defp middle({from_x, from_y}, {to_x, to_y}), do: {(from_x + to_x) / 2, (from_y + to_y) / 2}

  describe "names/0" do
    # Golden: `sketch_media()` less "pen"; its last is "spray", which is dots.
    test "is ggsketch's media in its order" do
      assert Medium.names() == Enum.map(@media, fn {medium, _, _, _} -> medium end) ++ [:spray]
    end
  end

  describe "a level line" do
    for {medium, opacities, ends, middle} <- @media do
      test "in #{medium} is its ribbons, as wide and as faint as ggsketch's" do
        {medium, opacities, {least_end, most_end}, {least_middle, most_middle}} =
          unquote(Macro.escape({medium, opacities, ends, middle}))

        drawings = Enum.map(1..40, fn seed -> draw(@line, medium, seed: seed) end)

        for ribbons <- drawings do
          assert Enum.map(ribbons, fn ribbon -> ribbon.fill_opacity end)
                 |> Enum.zip_with(opacities, fn ours, theirs -> abs(ours - theirs) < 0.005 end)
                 |> Enum.all?()

          assert length(ribbons) == length(opacities)

          assert Enum.all?(ribbons, fn ribbon ->
                   {ribbon.fill, ribbon.color} == {"#123456", :none}
                 end)
        end

        bodies =
          Enum.flat_map(drawings, fn ribbons ->
            Enum.filter(ribbons, fn ribbon -> ribbon.fill_opacity > 0.1 end)
          end)

        near_ends =
          Enum.flat_map(bodies, fn ribbon ->
            widths = widths(ribbon, 80)
            Enum.take(widths, 3) ++ Enum.take(widths, -3)
          end)

        near_middle =
          Enum.flat_map(bodies, fn ribbon -> Enum.slice(widths(ribbon, 80), 36, 8) end)

        # Its extremes sit where ggsketch's do, within a fifteenth of the widest.
        within = most_middle / 15
        assert_in_delta Enum.min(near_ends), least_end, within
        assert_in_delta Enum.max(near_ends), most_end, within
        assert_in_delta Enum.min(near_middle), least_middle, within
        assert_in_delta Enum.max(near_middle), most_middle, within
      end
    end

    # Golden: chalk's dust is 0.506 to 9.496 widths wide, evenly along it.
    test "in chalk lies on a dust up to ten times as wide as the line" do
      widths =
        Enum.flat_map(1..40, fn seed ->
          @line |> draw(:chalk, seed: seed) |> hd() |> widths(80)
        end)

      assert_in_delta Enum.min(widths), 0.5, 0.05
      assert_in_delta Enum.max(widths), 9.5, 0.05
    end

    # Golden: a quarter of the way along, ink's mean width is 1.20 and the brush's 1.29 (over 40
    # seeds and the points within 1.2% of the quarter), the swell half done, the brush's end taper
    # 0.71 of the way.
    test "swells by the smoothstep of its length, the brush's drawn out by a sine too" do
      for {medium, golden} <- [ink: 1.2, brush: 1.29] do
        quarter =
          for seed <- 1..40,
              [ribbon] = draw(@line, medium, seed: seed),
              {left, right} = sides(ribbon, 80),
              {{along, _} = from, to} <- Enum.zip(left, right),
              abs(along / 576 - 0.25) < 0.012,
              do: distance(from, to)

        assert_in_delta Enum.sum(quarter) / length(quarter), golden, 0.05
      end
    end

    # Golden: a rounded medium's tip is six points round half a circle as wide as its end; the
    # brush's come to a point and the square ones are cut across, two points a place.
    test "ends round, in a point or square, as its medium's do" do
      for {medium, _opacities, _ends, _middle} <- @media, ribbon <- draw(@line, medium) do
        reach = ribbon.points |> Enum.map(fn {x, _y} -> x end) |> Enum.max()

        if medium in [:brush | @square_ended] do
          assert length(ribbon.points) == 160
          assert_in_delta reach, 576.0, 1.0e-6
        else
          assert length(ribbon.points) == 172
          half = List.last(widths(ribbon, 80)) / 2
          assert_in_delta reach, 576 + half * :math.cos(:math.pi() / 14), 1.0e-6

          for point <- Enum.slice(ribbon.points, 80, 6) ++ Enum.take(ribbon.points, -6) do
            {end_x, end_half} =
              if elem(point, 0) > 288, do: {576.0, half}, else: {0.0, hd(widths(ribbon, 80)) / 2}

            assert_in_delta distance(point, {end_x, 0.0}), end_half, 1.0e-6
            assert elem(point, 0) < 0 or elem(point, 0) > 576
          end
        end
      end
    end

    test "is in proportion to the line's width" do
      # From one random state, as a sketch's own is seeded by the line it draws.
      [thin, thick] =
        for width <- [1.0, 3.0] do
          line = %{@line | stroke_width: width}
          {ribbons, _random} = Medium.draw(:ink, line, line.points, %Sketch{}, Rough.random(1, 0))
          ribbons
        end

      for {one, three} <- Enum.zip(widths(hd(thin), 80), widths(hd(thick), 80)),
          do: assert_in_delta(three, 3 * one, 1.0e-9)
    end

    # ggsketch's is at a quarter: it lays a line's alpha on twice.
    test "is half as opaque at an opacity of a half" do
      for {medium, _opacities, _ends, _middle} <- @media do
        whole = Enum.map(draw(@line, medium), fn ribbon -> ribbon.fill_opacity end)

        half =
          Enum.map(draw(%{@line | opacity: 0.5}, medium), fn ribbon -> ribbon.fill_opacity end)

        assert half == Enum.map(whole, fn opacity -> opacity / 2 end)
      end
    end

    test "takes no notice of its passes or its dashes, as ggsketch's" do
      plain = draw(@line, :pencil)
      assert draw(@line, :pencil, passes: 5) == plain

      assert Enum.map(draw(%{@line | dashes: [4.0, 2.0]}, :pencil), fn ribbon -> ribbon.dashes end) ==
               [:none, :none, :none]
    end

    test "of no colour draws nothing" do
      assert draw(%{@line | color: :none}, :charcoal) == []
    end

    # Golden: over 40 seeds at roughness 1 the ribbons' middles stray 3.48 points on average, the
    # pen's 3.61.
    test "strays as far as ggsketch's, chalk's dust along a path of its own" do
      strays =
        for seed <- 1..40,
            [ribbon] = draw(@line, :ink, seed: seed, roughness: 1),
            {left, right} = sides(ribbon, 80),
            {from, to} <- Enum.zip(left, right),
            do: abs(elem(middle(from, to), 1))

      assert_in_delta Enum.sum(strays) / length(strays), 3.48, 0.3

      starts =
        Enum.map(draw(@line, :chalk, roughness: 1), fn ribbon ->
          {[left | _], [right | _]} = sides(ribbon, 80)
          middle(left, right)
        end)

      [{dust_x, _}, {first_x, first_y}, {second_x, second_y}] = starts
      assert_in_delta first_x, second_x, 1.0e-9
      assert_in_delta first_y, second_y, 1.0e-9
      refute_in_delta dust_x, first_x, 1.0e-3
    end
  end

  describe "a corner" do
    # Golden: limit.R and corner.R, a marker's width at its corner: at a right angle 1.41 times its
    # own; at 151.9 degrees and sharper 3 times, where the mitre would be 4.1 and more; and its own
    # where it doubles back. Each within the marker's jitter, a twentieth.
    test "is mitred, the mitre at most three widths, and none where the line doubles back" do
      for {corner, times} <- [
            {[{0.0, 0.0}, {144.0, 0.0}, {144.0, 144.0}], 1.414},
            {[{0.0, 0.0}, {576.0, 144.0}, {0.0, 288.0}], 3.0},
            {[{0.0, 0.0}, {576.0, 0.0}, {0.0, 0.0}], 1.0}
          ] do
        [ribbon | _] = draw(%{@line | points: corner}, :marker)
        widths = widths(ribbon, div(length(ribbon.points), 2))
        at_corner = Enum.at(widths, div(length(widths), 2))
        assert_in_delta at_corner / 2.6, times, times * 0.051
      end
    end

    test "is a corner of the ribbon, its sides crossing it" do
      [ribbon | _] =
        draw(%{@line | points: [{0.0, 0.0}, {144.0, 0.0}, {144.0, 144.0}]}, :highlighter)

      {left, right} = sides(ribbon, div(length(ribbon.points), 2))
      centres = Enum.zip_with(left, right, &middle/2)

      assert Enum.any?(centres, fn centre -> distance(centre, {144.0, 0.0}) < 1.0e-6 end)
      # Left of a line running right then up is inside its corner.
      {left_x, left_y} = Enum.at(left, div(length(left), 2))
      assert left_x < 144 and left_y > 0
    end
  end

  # Golden: a line whose ends are one place is, at a linewidth of 10, a filled circle 34.14 points
  # wide in ink and 68.28 in the brush (21.34 points a width), and nothing in the marker.
  test "a line of no length is a dot as wide as its middle, or nothing where its ends are square" do
    place = {30.0, 40.0}

    for {medium, across} <- [ink: 1.6, brush: 3.2], sketch <- [[], [roughness: 2]] do
      assert [
               %Circle{x: 30.0, y: 40.0, radius: radius, fill: "#123456", color: :none} = dot
             ] =
               draw(
                 %{@line | points: [place, place], opacity: 0.5, stroke_width: 3.0},
                 medium,
                 sketch
               )

      assert_in_delta radius, 3 * across / 2, 1.0e-9
      assert dot.fill_opacity == 0.5
    end

    for medium <- @square_ended,
        do: assert(draw(%{@line | points: [place, place]}, medium) == [])
  end

  test "a segment is the ribbon of the line between its ends" do
    segment = %Segment{from: {0.0, 0.0}, to: {100.0, 50.0}, color: "#123456", stroke_width: 2.0}
    [ribbon] = draw(segment, :ink)
    {left, right} = sides(ribbon, 16)

    assert length(ribbon.points) == 2 * 16 + 12
    {start_x, start_y} = middle(hd(left), hd(right))
    {end_x, end_y} = middle(List.last(left), List.last(right))
    assert_in_delta start_x, 0.0, 1.0e-9
    assert_in_delta start_y, 0.0, 1.0e-9
    assert_in_delta end_x, 100.0, 1.0e-9
    assert_in_delta end_y, 50.0, 1.0e-9
  end

  describe "an arrow" do
    @right {[{0.0, 0.0}, {100.0, 0.0}], [{0.1, 0.0}, {99.9, 0.0}]}

    defp arrow(options) do
      {:ok, arrow} = Mark.validate_arrow(options)
      arrow
    end

    defp headed(line, arrow, medium) do
      line = %{line | arrow: Mark.head(arrow, line.color, line.opacity)}
      line |> draw(medium, arrow: arrow) |> Enum.filter(fn shape -> is_struct(shape, Line) end)
    end

    test "is drawn on a stub at each end it heads, pointing out along the line" do
      {[start, finish], [after_start, before_finish]} = @right
      line = %{@line | points: [start, finish]}

      for {ends, stubs} <- [
            last: [[before_finish, finish]],
            first: [[start, after_start]],
            both: [[start, after_start], [before_finish, finish]]
          ] do
        heads = headed(line, arrow(ends: ends), :ink)
        assert length(heads) == length(stubs)

        for {head, stub} <- Enum.zip(heads, stubs),
            {{x, y}, {expected_x, expected_y}} <- Enum.zip(head.points, stub) do
          assert_in_delta x, expected_x, 1.0e-6
          assert_in_delta y, expected_y, 1.0e-6
        end
      end

      [first, last] = headed(line, arrow(ends: :both), :ink)
      assert first.arrow == Mark.head(arrow(ends: :first), "#123456", 1.0)
      assert last.arrow == Mark.head(arrow(ends: :last), "#123456", 1.0)
    end

    test "of a sloping line points along it" do
      line = %{@line | points: [{0.0, 0.0}, {30.0, 40.0}]}
      [first, last] = headed(line, arrow(ends: :both), :marker)

      for {head, stub} <- [
            {first, [{0.0, 0.0}, {0.06, 0.08}]},
            {last, [{29.94, 39.92}, {30.0, 40.0}]}
          ],
          {{x, y}, {expected_x, expected_y}} <- Enum.zip(head.points, stub) do
        assert_in_delta x, expected_x, 1.0e-6
        assert_in_delta y, expected_y, 1.0e-6
      end
    end

    # Three pencil strokes a quarter opaque are 1 - 0.75³ opaque together.
    test "is in the line's look, as opaque as the ribbons together" do
      line = %{
        @line
        | opacity: 0.5,
          stroke_width: 2.0,
          line_end: :square,
          line_join: :mitre,
          mitre_limit: 4.0
      }

      arrow = arrow(type: :closed)
      [head] = headed(line, arrow, :pencil)

      assert_in_delta head.opacity, 0.5 * (1 - 0.75 ** 3), 1.0e-9
      assert head.arrow == Mark.head(arrow, "#123456", head.opacity)

      assert {head.color, head.stroke_width, head.line_end, head.line_join, head.mitre_limit} ==
               {"#123456", 2.0, :square, :mitre, 4.0}
    end

    test "of a colour with an alpha of its own, or a fill with one, is still found" do
      for {color, alpha, options} <- [
            {"#12345680", nil, [type: :closed]},
            {"#123456", nil, [type: :closed, fill: "#FF000080"]}
          ] do
        arrow = arrow(options)

        line = %{
          @line
          | opacity: Mark.opacity(color, alpha),
            arrow: Mark.head(arrow, color, alpha)
        }

        assert [_ribbon, %Line{}] = draw(line, :ink, arrow: arrow)
      end
    end

    test "is on no line without one, nor on a line of no length" do
      arrow = arrow(ends: :both)
      assert [%Polygon{}] = draw(@line, :ink, arrow: arrow)

      place = %{@line | points: [{1.0, 1.0}, {1.0, 1.0}], arrow: Mark.head(arrow, "#123456", 1.0)}
      assert [%Circle{}] = draw(place, :ink, arrow: arrow)
    end

    # A line whose colour changes along it is drawn in pieces, a head at the line's own ends alone.
    test "of a line in pieces is at the line's own ends alone" do
      svg = fn options ->
        %{"x" => [1, 2, 3, 4], "y" => [1, 1, 1, 1], "z" => [1, 2, 3, 4]}
        |> Plot.new(%{x: :x, y: :y, color: :z})
        |> GigSketch.geom_sketch_path([show_legend: false, medium: :ink, roughness: 0] ++ options)
        |> Giggly.to_svg()
        |> IO.iodata_to_binary()
      end

      count = fn text -> length(String.split(text, "<polyline")) - 1 end
      plain = count.(svg.([]))

      # A stub is a line, then its head another.
      assert count.(svg.(arrow: [ends: :last])) - plain == 2
      assert count.(svg.(arrow: [ends: :both])) - plain == 4
    end
  end

  # Golden: what each medium draws for a corner at roughness 1, from a fixed seed, moved by a change
  # to a calibration, a tip, a mitre or the random draws' order, and rewritten then
  # (`GigSketchTest.Snapshot`).
  test "each ribbon medium's drawing is its snapshot" do
    line = %{@line | points: [{0.0, 0.0}, {72.0, 36.0}, {100.0, -20.0}], stroke_width: 2.0}

    drawn =
      Enum.map(Medium.names() -- [:spray], fn medium ->
        {medium,
         Enum.map(draw(line, medium, roughness: 1), fn ribbon ->
           {ribbon.fill_opacity, ribbon.points}
         end)}
      end)

    assert_snapshot("media", drawn)
  end
end

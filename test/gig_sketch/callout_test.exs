defmodule GigSketch.CalloutTest do
  use ExUnit.Case, async: true

  alias Giggly.Plot

  # The callouts' layer, geom_sketch_callout/3, and annotate_sketch/3's `:callout`, drawn by
  # gig_sketch's own geom, `GigSketch.SketchCallout`. Every golden is read from a drawing of
  # ggsketch's, named by the probe that drew it, at 10 in by 8 in on a panel running 0 to 5
  # across and 0 to 4 up, as these plots are; a change to how a box, leader or head is drawn moves
  # them. A head's sides, a short leader and a key's square are each drawn with a point halfway
  # along, whose place moves with the seed even at roughness 0, so these compare their corners.

  @notes %{
    "x" => [1.5, 3.5, 2.5],
    "y" => [3, 3, 1],
    "xend" => [2.5, 2.5, nil],
    "yend" => [1.5, 1.5, nil],
    "label" => ["look here", "a longer note\non two lines", "no leader"]
  }
  @mapping %{x: :x, y: :y, xend: :xend, yend: :yend, label: :label}
  @flat [roughness: 0, n_passes: 1, seed: 1]
  @tip {371.21, 336.62}

  defp callouts(rows, options, mapping \\ @mapping) do
    rows
    |> Plot.new()
    |> Plot.xlim(0, 5)
    |> Plot.ylim(0, 4)
    |> GigSketch.geom_sketch_callout(mapping, options)
  end

  # A plot drawn at ggsketch's probes' size, 10 in by 8 in.
  defp svg(plot) do
    plot
    |> Giggly.to_svg(width: 960, height: 768)
    |> IO.iodata_to_binary()
  end

  # Each element of a kind, its points and style, in the order drawn.
  defp shapes(svg, element) do
    ~r/<#{element} points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [points, style] -> {points(points), style} end)
  end

  defp points(points) do
    points
    |> String.split()
    |> Enum.map(fn pair ->
      [x, y] = String.split(pair, ",")
      {String.to_float(x), String.to_float(y)}
    end)
  end

  # The strokes and polygons in the callouts' colour, in the order drawn, the panel's own left out.
  defp marks(svg, color \\ "#000000") do
    ~r/<(polyline|polygon) points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [element, points, style] -> {element, points(points), style} end)
    |> Enum.filter(fn {_element, _points, style} ->
      style =~ "stroke: #{color}" or style =~ "fill: #FFFFFF;" or style =~ "fill: #FFFFE0"
    end)
  end

  # The boxes' fills, each its points.
  defp fills(svg, fill \\ "#FFFFFF"),
    do: for({points, style} <- shapes(svg, "polygon"), style =~ "fill: #{fill}", do: points)

  # A box's extent, `{left, right, top, bottom}` on the page, and its outline's points.
  defp box(points) do
    {xs, ys} = Enum.unzip(points)
    {{Enum.min(xs), Enum.max(xs), Enum.min(ys), Enum.max(ys)}, points}
  end

  # Each label: its text, place and style.
  defp labels(svg) do
    ~r/<text x='([^']*)' y='([^']*)'[^>]*style='([^']*)'[^>]*>([^<]*)</
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [x, y, style, text] ->
      {text, {String.to_float(x), String.to_float(y)}, style}
    end)
    |> Enum.filter(fn {text, _place, _style} -> String.length(text) > 1 end)
  end

  # A stroke's corners, each side's halfway point left out.
  defp corners(points), do: Enum.take_every(points, 2)

  defp near?({x, y}, {golden_x, golden_y}),
    do: abs(x - golden_x) < 0.01 and abs(y - golden_y) < 0.01

  defp all_near?(points, golden),
    do: length(points) == length(golden) and Enum.all?(Enum.zip_with(points, golden, &near?/2))

  # Whether a box spans the golden extent and its outline passes through the golden point on its
  # bottom right corner's rounding, which moves in from the corner as the rounding grows.
  defp box_near?(
         {{left, right, top, bottom}, outline},
         {{gold_left, gold_right, gold_top, gold_bottom}, gold_corner}
       ),
       do:
         near?({left, right}, {gold_left, gold_right}) and
           near?({top, bottom}, {gold_top, gold_bottom}) and
           Enum.any?(outline, fn point -> near?(point, gold_corner) end)

  # How far a leader's farthest point lies from the straight line through its ends, to its left
  # as the page is read.
  defp bulge(points) do
    {start_x, start_y} = List.first(points)
    {end_x, end_y} = List.last(points)
    length = :math.sqrt((end_x - start_x) ** 2 + (end_y - start_y) ** 2)

    points
    |> Enum.map(fn {x, y} ->
      ((end_x - start_x) * (start_y - y) + (end_y - start_y) * (x - start_x)) / length
    end)
    |> Enum.max_by(&abs/1)
  end

  describe "the box" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's leader_straight, square and
    # box_looks at roughness 0 and one pass: each box its label's size and 0.06 in more all round,
    # or as `padding:` says, its corners a quarter of an ellipse `corner_radius:` of its half width
    # across and its half height up, filled white or as given.
    test "draws each box round its label, padded and rounded" do
      cases = [
        {[],
         [
           {{219.34, 273.4, 144.53, 160.77}, {273.0, 159.09}},
           {{459.51, 532.59, 136.58, 168.72}, {530.5, 166.73}},
           {{343.87, 398.55, 389.82, 406.06}, {398.15, 404.38}}
         ], "#FFFFFF"},
        {[corner_radius: 0],
         [
           {{219.34, 273.4, 144.53, 160.77}, {273.4, 160.77}},
           {{459.51, 532.59, 136.58, 168.72}, {532.59, 168.72}},
           {{343.87, 398.55, 389.82, 406.06}, {398.55, 406.06}}
         ], "#FFFFFF"},
        {[padding: 0.15 * 25.4, corner_radius: 0.8, fill: "lightyellow", size: 5],
         [
           {{206.3, 286.43, 136.96, 168.35}, {280.31, 163.17}},
           {{443.72, 548.38, 126.71, 178.59}, {540.38, 170.04}},
           {{330.75, 411.67, 382.24, 413.64}, {405.49, 408.46}}
         ], "#FFFFE0"}
      ]

      for {options, golden, fill} <- cases do
        svg = @notes |> callouts(options ++ @flat) |> svg()
        boxes = svg |> fills(fill) |> Enum.map(&box/1)
        assert length(boxes) == length(golden)
        assert Enum.all?(Enum.zip_with(boxes, golden, &box_near?/2))
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's leader_straight and box_looks:
    # each label centred on its place, each of its lines set in turn.
    test "sets each label at its place, centred, at its size" do
      for {options, golden, size} <- [
            {[],
             [
               {"look here", {246.37, 156.45}},
               {"a longer note", {496.05, 148.5}},
               {"on two lines", {496.05, 164.4}},
               {"no leader", {371.21, 401.74}}
             ], "11.04px"},
            {[size: 5],
             [
               {"look here", {246.37, 157.55}},
               {"a longer note", {496.05, 147.3}},
               {"on two lines", {496.05, 167.79}},
               {"no leader", {371.21, 402.84}}
             ], "14.23px"}
          ] do
        labels = @notes |> callouts(options ++ @flat) |> svg() |> labels()

        assert Enum.map(labels, fn {text, _place, _style} -> text end) ==
                 Enum.map(golden, fn {text, _place} -> text end)

        Enum.zip_with(labels, golden, fn {_text, place, style}, {_golden_text, golden_place} ->
          assert near?(place, golden_place)
          assert style =~ "font-size: #{size}"
        end)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's leader_straight: each callout
    # drawn whole before the next, its leader, its head, its box's fill, its outline, its label.
    test "draws each callout whole, in turn, its label over its box" do
      svg = @notes |> callouts(@flat) |> svg()

      order =
        ~r/<(polyline|polygon|text)[^>]*?(?:points='([\d.]+),|>([^<]*)<)/
        |> Regex.scan(svg, capture: :all_but_first)
        |> Enum.flat_map(fn
          ["text", _x, text] when text in ["look here", "a longer note", "no leader"] ->
            [text]

          [element, start | _rest] when start in ["251.88", "485.15", "219.34"] ->
            ["#{element} #{start}"]

          _other ->
            []
        end)

      assert order == [
               "polyline 251.88",
               "polygon 219.34",
               "polyline 219.34",
               "look here",
               "polyline 485.15",
               "a longer note",
               "no leader"
             ]

      kinds = svg |> marks() |> Enum.map(fn {element, _points, _style} -> element end)

      assert kinds ==
               ~w(polyline polyline polygon polyline polyline polyline polygon polyline polygon polyline)
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's no_fill: no fill at all.
    test "fills no box whose fill is missing" do
      svg = @notes |> callouts([fill: :none] ++ @flat) |> svg()
      assert fills(svg) == []
      assert length(marks(svg)) == 7
    end
  end

  describe "the leader" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's leader_straight, leader_elbow,
    # leader_curved and curved_neg at roughness 0 and one pass: each leader from where the line
    # from its box's centre to its target leaves the box, taken as square, to its target; an elbow
    # across to the target's x first; a curve 24 places along a quadratic Bézier bent to its left
    # by half the curvature of its length, in points, a point halfway between each two, 47 in all.
    test "runs from its box's edge to its target, straight, elbowed or curved" do
      for {options, golden} <- [
            {[], [{{251.88, 160.77}, 0.0}, {{485.15, 168.72}, 0.0}]},
            {[leader: :elbow], [{{251.88, 160.77}, 98.74}, {{485.15, 168.72}, -94.28}]},
            {[leader: :curved], [{{251.88, 160.77}, 15.91}, {{485.15, 168.72}, 15.19}]},
            {[leader: :curved, curvature: -0.6],
             [{{251.88, 160.77}, -31.82}, {{485.15, 168.72}, -30.38}]}
          ] do
        leaders =
          @notes
          |> callouts(options ++ @flat)
          |> svg()
          |> shapes("polyline")
          |> Enum.map(fn {points, _style} -> points end)
          |> Enum.filter(fn points -> length(points) > 3 and near?(List.last(points), @tip) end)

        assert length(leaders) == 2

        Enum.zip_with(leaders, golden, fn leader, {start, bulge} ->
          assert near?(List.first(leader), start)
          assert abs(bulge(leader) - bulge) < 0.01
        end)
      end

      [elbow, _other] =
        @notes
        |> callouts([leader: :elbow] ++ @flat)
        |> svg()
        |> shapes("polyline")
        |> Enum.map(fn {points, _style} -> points end)
        |> Enum.filter(fn points -> length(points) > 3 and near?(List.last(points), @tip) end)

      assert Enum.any?(elbow, fn point -> near?(point, {371.21, 160.77}) end)

      curved =
        @notes
        |> callouts([leader: :curved] ++ @flat)
        |> svg()
        |> shapes("polyline")
        |> Enum.map(fn {points, _style} -> points end)
        |> Enum.filter(fn points -> length(points) > 3 and near?(List.last(points), @tip) end)

      assert Enum.map(curved, &length/1) == [47, 47]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), edge.R and goldens.R's short_leader: a row
    # missing its target, or either end of it, has no leader; one whose target lies inside its box
    # has one, from its edge inward, and one near its box a head 0.07 in long.
    test "runs only to a whole target, however near" do
      edge = %{
        "x" => [3, 4],
        "y" => [3, 2],
        "xend" => [nil, 4.5],
        "yend" => [1, nil],
        "label" => ["half", "other half"]
      }

      assert edge
             |> callouts(@flat)
             |> svg()
             |> shapes("polyline")
             |> Enum.filter(fn {_points, style} -> style =~ "#000000" end)
             |> length() == 2

      near = %{
        "x" => [1, 4],
        "y" => [1, 3],
        "xend" => [1.2, 4],
        "yend" => [1.1, 3],
        "label" => ["near", "on it"]
      }

      strokes =
        near
        |> callouts(@flat)
        |> svg()
        |> marks()
        |> Enum.map(fn {_element, points, _style} -> points end)
        |> Enum.filter(fn points -> length(points) <= 5 end)
        |> Enum.map(&corners/1)

      assert [
               near_leader,
               near_head,
               inward,
               inward_head
             ] = strokes

      assert all_near?(near_leader, [{199.32, 390.39}, {208.92, 385.68}])
      assert all_near?(near_head, [{203.88, 385.78}, {208.92, 385.68}, {205.76, 389.6}])
      assert all_near?(inward, [{573.22, 152.65}, {558.47, 152.65}])
      assert all_near?(inward_head, [{563.04, 154.78}, {558.47, 152.65}, {563.04, 150.52}])
    end
  end

  describe "the leader's length" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe6.R's edge_leader: a target on its
    # box's edge, within 0.001 in of where the leader would start, has no leader; one 0.5 pt
    # beyond has one, its head at the shortest, 0.07 in.
    test "draws no leader shorter than 0.001 in" do
      rows = %{
        "x" => [2.5, 2.5],
        "y" => [1, 3],
        "xend" => [2.7190003204, 2.7230054470],
        "yend" => [1, 3],
        "label" => ["no leader", "no leader"]
      }

      strokes =
        for {"polyline", points, _style} <- rows |> callouts(@flat) |> svg() |> marks(),
            length(points) <= 5,
            do: corners(points)

      assert [leader, head] = strokes
      assert all_near?(leader, [{398.55, 152.65}, {399.05, 152.65}])
      assert all_near?(head, [{394.48, 150.52}, {399.05, 152.65}, {394.48, 154.78}])
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe5.R's mid_leader: a leader whose head,
    # 22% of its straight length, falls between 0.07 and 0.18 in.
    test "heads a leader 22% of its length, between the shortest and the longest" do
      rows = %{"x" => [1.5], "y" => [3], "xend" => [1.9], "yend" => [2.8], "label" => ["mid"]}

      strokes =
        for {"polyline", points, _style} <- rows |> callouts(@flat) |> svg() |> marks(),
            length(points) <= 12,
            do: points

      assert [leader, head] = strokes
      assert near?(List.first(leader), {259.59, 159.14})
      assert near?(List.last(leader), {296.31, 177.18})
      assert all_near?(corners(head), [{290.66, 170.17}, {296.31, 177.18}, {287.31, 177.0}])
    end
  end

  describe "the head" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's leader_straight, head_set,
    # head_bar, head_triangle_filled and head_dot at roughness 0 and one pass: each head at its
    # target, pointing along its leader's last stretch, 22% of the leader's straight length
    # between 0.07 and 0.18 in, or as `arrow_length:` says, its sides 25° from it or as
    # `arrow_angle:` says; drawn as an arrow's are.
    test "heads each leader as ggsketch does" do
      heads = fn options ->
        @notes
        |> callouts(options ++ @flat)
        |> svg()
        |> marks()
        |> Enum.map(fn {element, points, _style} -> {element, points} end)
        |> Enum.filter(fn {_element, points} -> length(points) <= 7 end)
        |> Enum.map(fn {element, points} -> {element, corners(points)} end)
      end

      assert [{"polyline", open}, {"polyline", other}] = heads.([])
      assert all_near?(open, [{369.15, 323.82}, @tip, {360.08, 329.97}])
      assert all_near?(other, [{382.34, 329.97}, @tip, {373.27, 323.82}])

      assert [{"polyline", set}, {"polyline", _other}] =
               heads.(arrow_length: 2.54, arrow_angle: 40)

      assert all_near?(set, [{371.94, 329.46}, @tip, {364.28, 334.65}])

      assert [{"polyline", bar}, {"polyline", _other}] = heads.(arrow_head: :bar)
      assert all_near?(bar, [{363.7, 341.71}, {378.72, 331.52}])

      filled_svg = @notes |> callouts([arrow_head: :triangle_filled] ++ @flat) |> svg()

      assert [filled, _other] =
               for(
                 {points, style} <- shapes(filled_svg, "polygon"),
                 style =~ "fill: #000000",
                 do: corners(points)
               )

      assert all_near?(filled, [{369.15, 323.82}, @tip, {360.08, 329.97}, {369.15, 323.82}])

      dots =
        Regex.scan(
          ~r/<circle cx='([^']*)' cy='([^']*)' r='([^']*)'/,
          @notes |> callouts([arrow_head: :dot] ++ @flat) |> svg(),
          capture: :all_but_first
        )

      assert dots == [["371.21", "336.62", "5.83"], ["371.21", "336.62", "5.83"]]
    end
  end

  describe "the strokes" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), r40.R, forty seeds at roughness 1 and two
    # passes: ggsketch's heads wander 0.30 pt from their lines on average, drawn at 0.6 of the
    # roughness, unbowed. Its leaders and boxes, drawn by hand as lines are, bowed 0.6, wander
    # 1.9 pt and 0.37 pt, and less unbowed.
    test "draws each stroke twice by hand, its head at 0.6 of its roughness, unbowed" do
      flat = @notes |> callouts(@flat) |> svg() |> marks()

      wander = fn options ->
        Enum.reduce(1..5, %{leader: [], head: [], box: []}, fn seed, wander ->
          drawn = @notes |> callouts([seed: seed] ++ options) |> svg() |> marks()
          assert length(drawn) == 17

          # The first callout's two leaders, two heads, fill and two outlines.
          [leader, other_leader, head, other_head, _fill, outline, other_outline | _rest] = drawn
          [flat_leader, flat_head, _flat_fill, flat_outline | _flat_rest] = flat

          %{
            leader: [mean_distance([leader, other_leader], flat_leader) | wander.leader],
            head: [mean_distance([head, other_head], flat_head) | wander.head],
            box: [mean_distance([outline, other_outline], flat_outline) | wander.box]
          }
        end)
        |> Map.new(fn {part, distances} -> {part, Enum.sum(distances) / length(distances)} end)
      end

      bowed = wander.([])
      unbowed = wander.(bowing: 0)

      assert_in_delta bowed.head, 0.3, 0.1
      assert_in_delta bowed.leader, 1.9, 0.4
      assert_in_delta bowed.box, 0.37, 0.1
      assert_in_delta unbowed.head, bowed.head, 1.0e-9
      assert bowed.leader > unbowed.leader + 0.2
      assert bowed.box > unbowed.box + 0.05
    end
  end

  defp mean_distance(strokes, {_element, line, _style}) do
    distances =
      for {_element, points, _style} <- strokes, point <- points, do: distance(point, line)

    Enum.sum(distances) / length(distances)
  end

  defp distance(point, line) do
    line
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [from, to] -> segment_distance(point, from, to) end)
    |> Enum.min()
  end

  defp segment_distance({x, y}, {from_x, from_y}, {to_x, to_y}) do
    across = to_x - from_x
    up = to_y - from_y
    along = ((x - from_x) * across + (y - from_y) * up) / (across ** 2 + up ** 2)
    along = along |> max(0.0) |> min(1.0)
    :math.sqrt((x - from_x - along * across) ** 2 + (y - from_y - along * up) ** 2)
  end

  describe "the looks" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's colour_alpha: each callout's
    # leader, head, outline and label in its own colour at its alpha, its fill at its alpha too,
    # its strokes its width.
    test "draws each callout in its own colour, alpha and width" do
      svg =
        @notes
        |> callouts([alpha: 0.5, linewidth: 1] ++ @flat, Map.put(@mapping, :color, :label))
        |> svg()

      for color <- ["#00BA38", "#F8766D", "#619CFF"] do
        strokes =
          for {points, style} <- shapes(svg, "polyline"),
              style =~ "stroke: #{color}",
              do: {points, style}

        assert strokes != []

        assert Enum.all?(strokes, fn {_points, style} ->
                 style =~ "stroke-width: 2.13" and style =~ "stroke-opacity: 0.50"
               end)
      end

      assert svg
             |> shapes("polygon")
             |> Enum.count(fn {_points, style} ->
               style =~ "fill: #FFFFFF; fill-opacity: 0.50"
             end) == 3

      assert [
               {"look here", _place, look_here},
               {"a longer note", _, longer},
               {"on two lines", _, _},
               {"no leader", _, no_leader}
             ] = labels(svg)

      assert look_here =~ "fill: #00BA38" and look_here =~ "fill-opacity: 0.50"
      assert longer =~ "fill: #F8766D"
      assert no_leader =~ "fill: #619CFF"
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's leader_straight: black, filled
    # white, 0.5 mm wide, labels 3.88 mm high in the default family.
    test "draws in ggsketch's looks unless given others" do
      svg = @notes |> callouts(@flat) |> svg()

      strokes = for {"polyline", _points, style} <- marks(svg), do: style
      assert length(strokes) == 7
      assert Enum.all?(strokes, fn style -> style =~ "stroke-width: 1.07" end)
      assert length(fills(svg)) == 3

      looks = for {_text, _place, style} <- labels(svg), do: style
      assert length(looks) == 4

      assert Enum.all?(looks, fn style ->
               style =~ "font-size: 11.04px" and
                 style =~ ~s(font-family: "Liberation Sans", Arial, Helvetica, sans-serif;) and
                 not (style =~ "fill-opacity")
             end)
    end
  end

  describe "the mapping" do
    test "takes a family and a group from its own mapping" do
      mapping = Map.merge(@mapping, %{family: :font, group: :label})

      svg =
        @notes
        |> Map.put("font", ["serif", "serif", "serif"])
        |> callouts(@flat, mapping)
        |> svg()

      looks = for {_text, _place, style} <- labels(svg), do: style
      assert length(looks) == 4
      assert Enum.all?(looks, fn style -> style =~ "serif" and not (style =~ "sans-serif") end)
    end
  end

  describe "the rows" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe5.R's missing_looks, identity scales:
    # a row missing its colour keeps its box's fill, its strokes and label unseen; one missing its
    # width keeps its fill and label, and draws no leader, head or outline.
    test "keeps a box's fill where its row is missing its colour or its width" do
      rows = %{
        "x" => [1.5, 3.5, 2.5],
        "y" => [3, 3, 1],
        "xend" => [2.5, 2.5, 4],
        "yend" => [1.5, 1.5, 2],
        "label" => ["no colour", "no fill", "no width"],
        "col" => [nil, "red", "blue"],
        "fil" => ["gold", nil, "gold"],
        "lw" => [0.5, 0.5, nil]
      }

      mapping = Map.merge(@mapping, %{color: :col, fill: :fil, linewidth: :lw})

      svg =
        rows
        |> callouts(@flat, mapping)
        |> Plot.scale_color_identity()
        |> Plot.scale_fill_identity()
        |> Plot.scale_linewidth_identity()
        |> svg()

      extents = for points <- fills(svg, "#FFD700"), do: points |> box() |> elem(0)

      assert [first, second] = extents

      assert all_near?([{elem(first, 0), elem(first, 2)}, {elem(first, 1), elem(first, 3)}], [
               {219.34, 144.53},
               {273.4, 160.77}
             ])

      assert all_near?([{elem(second, 0), elem(second, 2)}, {elem(second, 1), elem(second, 3)}], [
               {346.33, 389.82},
               {396.09, 406.06}
             ])

      assert for({text, _place, _style} <- labels(svg), do: text) == ["no fill", "no width"]
      assert marks(svg, "#0000FF") == []
      assert length(marks(svg, "#FF0000")) == 3
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), edge.R: an empty label a box of its padding
    # across and a line high; a row missing its label, or its place, nothing at all.
    test "draws a box for an empty label, and nothing for a row missing its label or place" do
      rows = %{
        "x" => [1, 2, 3, nil],
        "y" => [1, 2, 3, 2],
        "xend" => [nil, 2, nil, 4],
        "yend" => [nil, 1, 1, 1],
        "label" => ["", nil, "half", "gone"]
      }

      svg = rows |> callouts(@flat) |> svg()

      assert [empty, half] = svg |> fills() |> Enum.map(&box/1)
      assert box_near?(empty, {{179.63, 188.27, 389.82, 406.06}, {187.74, 405.59}})
      assert box_near?(half, {{420.41, 446.85, 144.53, 160.77}, {446.09, 159.77}})

      assert Enum.map(labels(svg), fn {text, place, _style} -> {text, place} end) == [
               {"half", {433.63, 156.45}}
             ]
    end
  end

  describe "the legend" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's legend and keybig.R: no keys
    # unless `show_legend:` asks; each a square from 0.12 to 0.88 of its key, hatched in the fill
    # 0.22 in apart and outlined in the colour, by hand; each key as big as its label's size and
    # its line's width together, where that is more than the theme's.
    test "draws its keys only when show_legend: says so, each a hatched square" do
      colored = Map.put(@mapping, :color, :label)

      squares = fn svg ->
        for {points, style} <- shapes(svg, "polyline"),
            style =~ "stroke: #00BA38",
            length(points) == 9,
            do: corners(points)
      end

      assert @notes |> callouts(@flat, colored) |> svg() |> squares.() == []

      svg = @notes |> callouts([show_legend: true] ++ @flat, colored) |> svg()

      assert [square] = squares.(svg)

      assert all_near?(square, [
               {636.98, 289.58},
               {650.11, 289.58},
               {650.11, 276.45},
               {636.98, 276.45},
               {636.98, 289.58}
             ])

      hatches =
        for {[{x, y} | _rest] = points, style} <- shapes(svg, "polyline"),
            style =~ "stroke: #FFFFFF",
            x > 630 and y > 276 and y < 291,
            do: points

      assert [hatch] = hatches
      assert all_near?(hatch, [{636.98, 289.58}, {650.11, 276.45}])

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe5.R's legend_alpha: each key's
      # strokes 0.5 mm wide, its outline and hatching at the layer's alpha.
      faint = @notes |> callouts([alpha: 0.5, show_legend: true] ++ @flat, colored) |> svg()

      [{_points, outline}] =
        for {points, style} <- shapes(faint, "polyline"),
            style =~ "stroke: #00BA38",
            length(points) == 9,
            do: {points, style}

      assert outline =~ "stroke-width: 1.07" and outline =~ "stroke-opacity: 0.50"

      assert Enum.any?(shapes(faint, "polyline"), fn {points, style} ->
               style =~ "stroke: #FFFFFF; stroke-opacity: 0.50" and
                 all_near?(points, [{636.98, 289.58}, {650.11, 276.45}])
             end)

      big =
        %{"x" => [1.5, 3.5], "y" => [3, 3], "label" => ["a", "b"]}
        |> callouts([size: 8, show_legend: true] ++ @flat, %{
          x: :x,
          y: :y,
          label: :label,
          color: :label
        })
        |> svg()

      keys =
        ~r/<rect [^>]*width='([^']*)' height='([^']*)' style='[^']*fill: #EBEBEB/
        |> Regex.scan(big, capture: :all_but_first)
        |> Enum.filter(fn [width, _height] -> String.to_float(width) < 100 end)

      assert keys == [["24.09", "24.09"], ["24.09", "24.09"]]

      assert Enum.any?(shapes(big, "polyline"), fn {points, _style} ->
               points
               |> Enum.take_every(2)
               |> all_near?([
                 {677.46, 280.07},
                 {695.78, 280.07},
                 {695.78, 261.76},
                 {677.46, 261.76},
                 {677.46, 280.07}
               ])
             end)
    end
  end

  describe "the layer's options" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the function's formals: a padding of
    # 0.06 in, here in millimetres.
    test "takes ggsketch's defaults" do
      options = NimbleOptions.validate!([], GigSketch.SketchCallout.options())

      assert Map.take(Map.new(options), [
               :roughness,
               :bowing,
               :n_passes,
               :padding,
               :corner_radius,
               :leader,
               :curvature,
               :arrow_head,
               :arrow_length,
               :arrow_angle
             ]) == %{
               roughness: 1,
               bowing: 0.6,
               n_passes: 2,
               padding: 0.06 * 25.4,
               corner_radius: 0.3,
               leader: :straight,
               curvature: 0.3,
               arrow_head: :triangle_open,
               arrow_length: :auto,
               arrow_angle: 25
             }
    end

    test "refuses what it cannot draw, naming the option" do
      for {option, value} <- [
            padding: -1,
            corner_radius: 1.5,
            leader: :wavy,
            curvature: "a",
            arrow_head: :star,
            arrow_length: 0,
            arrow_angle: "a"
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/#{option}/, fn ->
          callouts(@notes, [{option, value}])
        end
      end

      assert_raise ArgumentError,
                   ~r/^GigSketch.geom_sketch_callout\/3 cannot use :linetype/,
                   fn ->
                     @notes
                     |> Plot.new()
                     |> GigSketch.geom_sketch_callout(Map.put(@mapping, :linetype, :x), [])
                   end

      assert_raise ArgumentError, ~r/label/, fn ->
        @notes |> Plot.new(%{x: :x, y: :y}) |> GigSketch.geom_sketch_callout() |> svg()
      end
    end
  end

  describe "annotate_sketch/3" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), goldens.R's annotate_sketch_callout(): a
    # callout drawn as a layer's is. Its axes are titled as ggsketch's are, whose annotations,
    # built by its layer functions, title them.
    test "draws a callout, its leader and label" do
      svg =
        Plot.new()
        |> Plot.xlim(0, 5)
        |> Plot.ylim(0, 4)
        |> Plot.labs(x: "x", y: "y")
        |> GigSketch.annotate_sketch(
          :callout,
          [x: 1.5, y: 3, label: "hello", xend: 3, yend: 1] ++ @flat
        )
        |> svg()

      assert [{"hello", place, _style}] = labels(svg)
      assert near?(place, {246.37, 156.45})
      assert [box] = svg |> fills() |> Enum.map(&box/1)
      assert box_near?(box, {{230.39, 262.35, 144.53, 160.77}, {261.44, 159.77}})

      assert [{"polyline", leader, _}, {"polyline", head, _}, _fill, _outline] = marks(svg)

      assert near?(List.first(leader), {252.57, 160.77}) and
               near?(List.last(leader), {433.63, 397.94})

      assert all_near?(corners(head), [{430.86, 385.28}, {433.63, 397.94}, {422.15, 391.93}])
    end
  end
end

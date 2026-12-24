defmodule GigSketch.ArrowTest do
  use ExUnit.Case, async: true

  alias Giggly.Plot

  # The arrows' layer, geom_sketch_arrow/3, and annotate_sketch/3's `:arrow`, drawn by
  # gig_sketch's own geom, `GigSketch.SketchArrow`. Every golden is read from a drawing of
  # ggsketch's, named by the probe that drew it, at 10 in by 8 in on a panel running 0 to 5
  # across and 0 to 4 up, as these plots are; a change to how an arrow is bent, headed or
  # labelled moves them.

  @arrows %{"x" => [1, 1, 1], "y" => [1, 2, 3], "xend" => [4, 4, 2], "yend" => [1, 3, 3]}
  @across %{"x" => [1], "y" => [1], "xend" => [4], "yend" => [1]}
  @mapping %{x: :x, y: :y, xend: :xend, yend: :yend}
  @flat [roughness: 0, n_passes: 1, seed: 1]

  defp arrows(rows, options, mapping \\ @mapping) do
    rows
    |> Plot.new(mapping)
    |> Plot.xlim(0, 5)
    |> Plot.ylim(0, 4)
    |> GigSketch.geom_sketch_arrow(options)
  end

  # A plot drawn at ggsketch's probes' size, 10 in by 8 in.
  defp svg(plot) do
    plot
    |> Giggly.to_svg(width: 960, height: 768)
    |> IO.iodata_to_binary()
  end

  # Each element of a kind whose style holds `style`, its points, in the order drawn.
  defp drawn(svg, element, style) do
    ~r/<#{element} points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.filter(fn [_points, styled] -> styled =~ style end)
    |> Enum.map(fn [points, _style] -> points(points) end)
  end

  defp points(points) do
    points
    |> String.split()
    |> Enum.map(fn pair ->
      [x, y] = String.split(pair, ",")
      {String.to_float(x), String.to_float(y)}
    end)
  end

  # The black strokes: each arrow's shaft, then its heads.
  defp strokes(svg), do: drawn(svg, "polyline", "stroke: #000000")

  # Each polyline: its points and style, in the order drawn.
  defp polylines(svg) do
    ~r/<polyline points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [points, style] -> {points(points), style} end)
  end

  # Each circle: its centre, radius and style.
  defp circles(svg) do
    ~r/<circle cx='([^']*)' cy='([^']*)' r='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [x, y, radius, style] ->
      {{String.to_float(x), String.to_float(y)}, String.to_float(radius), style}
    end)
  end

  # Each text's style, by its text.
  defp text_styles(svg) do
    ~r/<text [^>]*style='([^']*)'[^>]*>([^<]*)</
    |> Regex.scan(svg, capture: :all_but_first)
    |> Map.new(fn [style, text] -> {text, style} end)
  end

  # Each label: its text, place and anchor, `:start` where it names none.
  defp labels(svg) do
    ~r/<text x='([^']*)' y='([^']*)'( text-anchor='([^']*)')?[^>]*>([^<]*)</
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [x, y, _anchored, anchor, text] ->
      {text, {String.to_float(x), String.to_float(y)},
       if(anchor == "", do: "start", else: anchor)}
    end)
    |> Enum.filter(fn {text, _place, _anchor} ->
      String.length(text) > 1 or text in ["s", "e"]
    end)
  end

  defp near?({x, y}, {golden_x, golden_y}),
    do: abs(x - golden_x) < 0.01 and abs(y - golden_y) < 0.01

  defp all_near?(points, golden),
    do: length(points) == length(golden) and Enum.all?(Enum.zip_with(points, golden, &near?/2))

  # How far a shaft's farthest point lies from the straight line through its ends, to the left of
  # the arrow as the page is read.
  # A stroke's corners, without the point ggsketch draws halfway along each side, whose place along
  # it moves with the seed even at roughness 0.
  defp corners(points), do: Enum.take_every(points, 2)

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

  describe "the shaft" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), draw1.R and probe2.R at roughness 0 and one
    # pass: each shaft's ends, how far it bows out, and its head's two wings either side of its tip,
    # each arrow bent by half its curvature of its length to its left, `:auto` 0.3 to the left of
    # one running right or straight up, to the right of one running left; each shaft 40 places along
    # its curve, a point drawn halfway between each two, 79 in all, as ggsketch draws them.
    test "bends each arrow by its curvature, or by which way it runs" do
      cases = [
        {arrows(@arrows, @flat),
         [
           {{183.95, 397.94}, {558.47, 397.94}, 22.06, [{547.16, 389.02}, {544.37, 400.87}]},
           {{183.95, 275.3}, {558.47, 152.65}, 24.61, [{544.97, 147.65}, {545.96, 159.78}]},
           {{183.95, 152.65}, {308.79, 152.65}, 7.35, [{297.48, 143.73}, {294.69, 155.58}]}
         ]},
        {arrows(
           %{"x" => [4, 3.5], "y" => [1, 0.5], "xend" => [1, 3.5], "yend" => [1, 3.5]},
           @flat
         ),
         [
           {{558.47, 397.94}, {183.95, 397.94}, -22.06, [{198.05, 400.87}, {195.26, 389.02}]},
           {{496.05, 459.26}, {496.05, 91.33}, 35.09, [{485.71, 101.35}, {497.08, 105.69}]}
         ]},
        {arrows(@across, [curvature: -0.5] ++ @flat),
         [{{183.95, 397.94}, {558.47, 397.94}, -36.77, [{544.1, 397.05}, {548.55, 408.38}]}]},
        {arrows(@across, [curvature: 1] ++ @flat),
         [{{183.95, 397.94}, {558.47, 397.94}, 73.54, [{551.97, 385.09}, {544.45, 394.66}]}]},
        {arrows(@arrows, [curvature: 0] ++ @flat),
         [
           {{183.95, 397.94}, {558.47, 397.94}, 0.0, [{545.42, 391.85}, {545.42, 404.03}]},
           {{183.95, 275.3}, {558.47, 152.65}, 0.0, [{544.17, 150.93}, {547.96, 162.5}]},
           {{183.95, 152.65}, {308.79, 152.65}, 0.0, [{295.74, 146.57}, {295.74, 158.74}]}
         ]}
      ]

      for {plot, golden} <- cases do
        drawn = plot |> svg() |> strokes() |> Enum.chunk_every(2)
        assert length(drawn) == length(golden)

        Enum.zip_with(drawn, golden, fn [shaft, head], {start, finish, bulge, [wing, other]} ->
          assert length(shaft) == 79
          assert near?(List.first(shaft), start) and near?(List.last(shaft), finish)
          assert abs(bulge(shaft) - bulge) < 0.1
          assert all_near?(corners(head), [wing, finish, other])
        end)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), r1.R, five seeds at roughness 1 and two
    # passes: ggsketch's shafts wander 0.44 pt from their curve on average, their heads 0.30 pt from
    # theirs; a shaft drawn by hand as a line is, its heads at 0.6 of its roughness, unbowed, each
    # twice.
    test "wanders from its curve about as far as ggsketch's arrows do" do
      [flat_shaft, flat_head] = @across |> arrows(@flat) |> svg() |> strokes()

      {shafts, heads} =
        Enum.reduce(1..5, {[], []}, fn seed, {shafts, heads} ->
          strokes = @across |> arrows(seed: seed) |> svg() |> strokes()
          assert length(strokes) == 4
          [shaft, other_shaft, head, other_head] = strokes
          {[shaft, other_shaft | shafts], [head, other_head | heads]}
        end)

      assert_in_delta mean_distance(shafts, flat_shaft), 0.44, 0.1
      assert_in_delta mean_distance(heads, flat_head), 0.3, 0.15
    end
  end

  defp mean_distance(strokes, line) do
    distances = for stroke <- strokes, point <- stroke, do: distance(point, line)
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

  describe "the heads" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), draw1.R at roughness 0 and one pass, an arrow
    # 3 across, its head 0.2 in long and 25° either side of its shaft: an open head its two wings
    # and tip as one stroke; a filled triangle, a barb notched 1.25 of its length back and a
    # fishtail notched 0.35 back, each a polygon filled black and outlined; a dot 0.45 of its length
    # across, filled, unstroked; a bar 1.4 of its length long across its tip.
    test "draws each head as ggsketch draws it" do
      head = fn name -> @across |> arrows([curvature: 0, arrow_head: name] ++ @flat) |> svg() end
      tip = {558.47, 397.94}
      wings = [{545.42, 391.85}, {545.42, 404.03}]

      assert [_shaft, open] = strokes(head.(:triangle_open))
      assert all_near?(corners(open), [{545.42, 391.85}, tip, {545.42, 404.03}])

      for {name, golden} <- [
            triangle_filled: [{545.42, 391.85}, tip, {545.42, 404.03}, {545.42, 391.85}],
            barb: [tip | wings] |> List.insert_at(2, {540.47, 397.94}) |> Kernel.++([tip]),
            fishtail: [tip | wings] |> List.insert_at(2, {553.43, 397.94}) |> Kernel.++([tip])
          ] do
        svg = head.(name)
        assert [filled] = drawn(svg, "polygon", "fill: #000000")
        assert all_near?(corners(filled), golden)
        assert [_shaft, outline] = strokes(svg)
        assert all_near?(corners(outline), golden)
      end

      dot = head.(:dot)
      assert [_shaft] = strokes(dot)

      assert [{{558.47, 397.94}, 6.48, style}] = circles(dot)
      assert style =~ "stroke: none; fill: #000000;"

      assert [_shaft, bar] = strokes(head.(:bar))
      assert near?(List.first(bar), {558.47, 408.02}) and near?(List.last(bar), {558.47, 387.86})
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R at roughness 0 and one pass, an arrow
    # 1 across and 1.5 up: each head turned with its shaft, a bar across it, a barb and a fishtail
    # notched back along it, a dot round its tip.
    test "turns each head with its shaft" do
      slanted = %{"x" => [1], "y" => [1], "xend" => [2], "yend" => [2.5]}
      head = fn name -> slanted |> arrows([curvature: 0, arrow_head: name] ++ @flat) |> svg() end
      tip = {308.79, 213.97}

      assert [_shaft, bar] = strokes(head.(:bar))
      assert near?(List.first(bar), {317.13, 219.63}) and near?(List.last(bar), {300.45, 208.31})

      for {name, notch} <- [barb: {298.68, 228.87}, fishtail: {305.96, 218.14}] do
        assert [filled] = drawn(head.(name), "polygon", "fill: #000000")
        assert all_near?(corners(filled), [tip, {296.43, 221.36}, notch, {306.5, 228.19}, tip])
      end

      assert [{^tip, 6.48, _style}] = circles(head.(:dot))
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), draw1.R at roughness 0 and one pass: the
    # first end's head points back along the shaft, drawn after the last end's.
    test "puts a head at each end ends: names" do
      last = [{545.42, 391.85}, {558.47, 397.94}, {545.42, 404.03}]
      first = [{197.0, 404.03}, {183.95, 397.94}, {197.0, 391.85}]

      for {ends, golden} <- [last: [last], first: [first], both: [last, first]] do
        [_shaft | heads] =
          @across |> arrows([curvature: 0, ends: ends] ++ @flat) |> svg() |> strokes()

        assert length(heads) == length(golden)

        assert Enum.all?(
                 Enum.zip_with(heads, golden, fn head, ends -> all_near?(corners(head), ends) end)
               )
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R and probe3.R at roughness 0 and one
    # pass: an arrow 0.1 across takes a head 0.07 in long, ones 0.6 and 4 across 0.2 in, one 0.3
    # across and 0.3 up 22% of its length; arrow_length = 0.1 in, given here as 2.54 mm, and
    # arrow_angle = 40 set it.
    test "sizes each head by its arrow's length, or as given" do
      rows = %{
        "x" => [1, 1, 0.5],
        "y" => [1, 2, 3],
        "xend" => [1.1, 1.6, 4.5],
        "yend" => [1, 2, 3]
      }

      [_short, short, _middling, middling, _long, long] =
        rows |> arrows([curvature: 0] ++ @flat) |> svg() |> strokes()

      assert all_near?(corners(short), [{191.87, 395.81}, {196.43, 397.94}, {191.87, 400.07}])
      assert all_near?(corners(middling), [{245.8, 269.21}, {258.85, 275.3}, {245.8, 281.38}])
      assert all_near?(corners(long), [{607.84, 146.57}, {620.89, 152.65}, {607.84, 158.74}])

      slanted = %{"x" => [1], "y" => [1], "xend" => [1.3], "yend" => [1.3]}
      [_shaft, slanted] = slanted |> arrows([curvature: 0] ++ @flat) |> svg() |> strokes()
      assert all_near?(corners(slanted), [{210.51, 365.0}, {221.4, 361.15}, {217.35, 371.96}])

      long_only = %{"x" => [0.5], "y" => [3], "xend" => [4.5], "yend" => [3]}
      options = [curvature: 0, arrow_length: 2.54, arrow_angle: 40] ++ @flat
      [_shaft, set] = long_only |> arrows(options) |> svg() |> strokes()
      assert all_near?(corners(set), [{615.37, 148.02}, {620.89, 152.65}, {615.37, 157.28}])
    end
  end

  describe "the labels" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R at roughness 0 and one pass: each
    # label is set back 0.012 of the panel from its tail along each axis its arrow runs, justified
    # away from it, centred along an axis it does not run, and drawn after every arrow.
    test "sets each label at its tail, away from its arrow, after every arrow" do
      rows = %{
        "x" => [2, 2, 2, 2],
        "y" => [2, 2, 2, 2],
        "xend" => [4, 0.5, 2, 3],
        "yend" => [3.5, 0.5, 0.5, 2],
        "label" => ["ne", "sw", "s", "e"]
      }

      svg = rows |> arrows([curvature: 0] ++ @flat, Map.put(@mapping, :label, :label)) |> svg()

      assert labels(svg) == [
               {"ne", {300.55, 289.37}, "end"},
               {"sw", {317.03, 268.82}, "start"},
               {"s", {308.79, 268.82}, "middle"},
               {"e", {300.55, 279.09}, "end"}
             ]

      [arrows, labelled] = String.split(svg, "<text x='300.55' y='289.37'", parts: 2)
      assert length(strokes(arrows)) == 8
      assert strokes(labelled) == []
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R at roughness 0 and one pass: a label
    # of two lines, each line set as ggsketch sets it.
    test "sets each line of a label" do
      rows = Map.put(@across, "label", ["top line\nbottom line"])
      svg = rows |> arrows([curvature: 0] ++ @flat, Map.put(@mapping, :label, :label)) |> svg()

      assert labels(svg) == [
               {"top line", {175.71, 393.79}, "end"},
               {"bottom line", {175.71, 409.69}, "end"}
             ]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R: a missing label and an empty one
    # draw none.
    test "draws no label that is missing or empty" do
      rows = %{
        "x" => [1, 1, 1],
        "y" => [1, 2, 3],
        "xend" => [4, 4, 4],
        "yend" => [1, 2, 3],
        "label" => [nil, "", "kept"]
      }

      svg = rows |> arrows([curvature: 0] ++ @flat, Map.put(@mapping, :label, :label)) |> svg()
      assert labels(svg) == [{"kept", {175.71, 156.45}, "end"}]
      assert length(strokes(svg)) == 6
    end
  end

  describe "the looks" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R: each arrow in its own colour at
    # alpha 0.5, 1 mm wide, its label too, 5 mm high, and its key.
    test "draws each arrow and its label in its own colour and alpha, its width and size" do
      rows = %{
        "x" => [1, 1],
        "y" => [1, 2],
        "xend" => [4, 4],
        "yend" => [1, 2],
        "g" => ["a", "b"],
        "label" => ["one", "two"]
      }

      mapping = @mapping |> Map.put(:color, :g) |> Map.put(:label, :label)
      options = [curvature: 0, alpha: 0.5, linewidth: 1, size: 5, show_legend: true] ++ @flat
      svg = rows |> arrows(options, mapping) |> svg()

      styles = text_styles(svg)

      for {color, label} <- [{"#F8766D", "one"}, {"#00BFC4", "two"}] do
        assert length(
                 drawn(
                   svg,
                   "polyline",
                   "stroke-width: 2.13; stroke: #{color}; stroke-opacity: 0.50;"
                 )
               ) == 3

        assert styles[label] =~ "font-size: 14.23px; fill: #{color}; fill-opacity: 0.50;"
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R at roughness 0 and one pass: unless
    # given, an arrow black and 0.5 mm wide, its label 3.88 mm high in the default family.
    test "draws in ggsketch's looks unless given others" do
      svg =
        @across
        |> Map.put("label", ["look"])
        |> arrows(@flat, Map.put(@mapping, :label, :label))
        |> svg()

      assert [shaft, head] =
               for({_points, style} <- polylines(svg), style =~ "#000000", do: style)

      assert shaft == head and shaft =~ "stroke-width: 1.07; stroke: #000000;"
      assert text_styles(svg)["look"] =~ ~s(font-size: 11.04px; font-family: "Liberation Sans")
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe4.R at roughness 0 and one pass: an arrow
    # missing its colour is drawn unstroked, one missing its width not at all.
    test "draws no line for a row missing its colour or width" do
      rows = %{
        "x" => [1, 1],
        "y" => [1, 2],
        "xend" => [4, 4],
        "yend" => [1, 2],
        "c" => ["red", nil],
        "w" => [1, nil]
      }

      for {aesthetic, column, scale} <- [
            {:color, :c, &Plot.scale_color_identity/1},
            {:linewidth, :w, &Plot.scale_linewidth_identity/1}
          ] do
        svg =
          rows
          |> arrows([curvature: 0] ++ @flat, Map.put(@mapping, aesthetic, column))
          |> scale.()
          |> svg()

        # The second arrow's strokes, along y = 2 inside the panel.
        second =
          for {points, style} <- polylines(svg),
              Enum.all?(points, fn {x, y} -> x > 150 and abs(y - 275.3) < 10 end),
              do: style

        assert Enum.all?(second, fn style -> style =~ ~r/stroke: none|stroke-width: 0.00/ end)
      end
    end

    test "takes a family and a group from its own mapping" do
      svg =
        @across
        |> Map.merge(%{"f" => ["serif"], "l" => ["one"]})
        |> Plot.new(@mapping)
        |> GigSketch.geom_sketch_arrow(%{family: :f, group: :f, label: :l}, @flat)
        |> svg()

      assert text_styles(svg)["one"] =~ ~r/font-family: [^;]*serif/
      refute text_styles(svg)["one"] =~ "sans-serif"
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R: a row missing an end draws nothing,
    # its tail as its tip.
    test "draws no arrow for a row missing an end" do
      rows = %{"x" => [1, 1, nil], "y" => [1, 2, 3], "xend" => [4, nil, 4], "yend" => [1, 2, 3]}
      assert [_shaft, _head] = rows |> arrows([curvature: 0] ++ @flat) |> svg() |> strokes()
    end
  end

  describe "the legend" do
    @looked %{"x" => [1, 1], "y" => [1, 2], "xend" => [4, 4], "yend" => [1, 2], "g" => ["a", "b"]}

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R: show.legend = FALSE unless given;
    # each key a wavy line through a tenth, four tenths, six tenths and nine tenths of its width, a
    # twentieth above and below its middle, a point halfway along each side, drawn in its line
    # type, though the arrows are drawn solid.
    test "draws its keys only when show_legend: says so, each a wave in the key's line type" do
      keys = fn svg ->
        for stroke <- strokes(svg), length(stroke) == 7, do: corners(stroke)
      end

      unshown = @looked |> arrows([curvature: 0] ++ @flat, Map.put(@mapping, :color, :g)) |> svg()
      assert keys.(unshown) == []
      refute Map.has_key?(text_styles(unshown), "g")

      options = [curvature: 0, show_legend: true] ++ @flat
      svg = @looked |> arrows(options, Map.put(@mapping, :linetype, :g)) |> svg()
      assert Map.has_key?(text_styles(svg), "g")
      assert [solid, dashed] = keys.(svg)

      assert all_near?(solid, [
               {683.12, 274.32},
               {688.3, 273.46},
               {691.76, 275.19},
               {696.94, 274.32}
             ])

      assert all_near?(dashed, [
               {683.12, 291.6},
               {688.3, 290.74},
               {691.76, 292.47},
               {696.94, 291.6}
             ])

      assert svg |> drawn("polyline", "stroke-dasharray") |> Enum.map(&corners/1) == [dashed]

      # Golden: probe3.R, a blank line type's key draws nothing.
      blank =
        @looked
        |> arrows(options, Map.put(@mapping, :linetype, :g))
        |> Plot.scale_linetype_manual(values: [:solid, :blank])
        |> svg()

      assert keys.(blank) == [solid]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe3.R at roughness 0 and one pass: each key
    # as wide and as high as its label's size and its line's width together, 8.5 mm with a line 8 mm
    # wide, 12.5 mm with labels 12 mm high, as ggplot2 sizes a key whose drawing names no size.
    test "sizes each key by its label's size and its line's width" do
      for {options, golden} <- [
            {[linewidth: 8],
             [{668.36, 266.12}, {678.46, 264.44}, {685.2, 267.81}, {695.3, 266.12}]},
            {[size: 12], [{666.78, 265.25}, {677.41, 263.47}, {684.49, 267.02}, {695.12, 265.25}]}
          ] do
        [first_key | _rest] =
          @looked
          |> arrows(
            [curvature: 0, show_legend: true] ++ options ++ @flat,
            Map.put(@mapping, :color, :g)
          )
          |> svg()
          |> polylines()
          |> Enum.filter(fn {points, _style} -> length(points) == 7 end)
          |> Enum.map(fn {points, _style} -> corners(points) end)

        assert all_near?(first_key, golden)
      end
    end
  end

  describe "the layer's options" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the function's formals.
    test "takes ggsketch's defaults" do
      options = NimbleOptions.validate!([], GigSketch.SketchArrow.options())

      assert Map.take(Map.new(options), [
               :roughness,
               :bowing,
               :n_passes,
               :curvature,
               :arrow_head,
               :arrow_length,
               :arrow_angle,
               :ends,
               :label_gap
             ]) == %{
               roughness: 1,
               bowing: 1,
               n_passes: 2,
               curvature: :auto,
               arrow_head: :triangle_open,
               arrow_length: :auto,
               arrow_angle: 25,
               ends: :last,
               label_gap: 0.012
             }
    end

    test "refuses what it cannot draw, naming the option" do
      for {option, value} <- [
            curvature: "a",
            arrow_head: :star,
            arrow_length: 0,
            arrow_angle: "a",
            ends: :middle,
            label_gap: "a"
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/#{option}/, fn ->
          arrows(@across, [{option, value}])
        end
      end

      assert_raise NimbleOptions.ValidationError, ~r/"bent"/, fn ->
        arrows(@across, curvature: "bent")
      end

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_arrow\/3 cannot use :fill/, fn ->
        @across |> Plot.new() |> GigSketch.geom_sketch_arrow(Map.put(@mapping, :fill, :x), [])
      end

      assert_raise ArgumentError, ~r/xend/, fn ->
        %{"x" => [1], "y" => [1], "yend" => [2]}
        |> Plot.new(%{x: :x, y: :y, yend: :yend})
        |> GigSketch.geom_sketch_arrow()
        |> svg()
      end
    end
  end

  describe "annotate_sketch/3" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), draw1.R's annotate_sketch_arrow(): its label
    # set at its tail as a layer's is. Its axes are titled as ggsketch's are, whose annotations,
    # built by its layer functions, title them.
    test "draws an arrow and its label" do
      svg =
        Plot.new()
        |> Plot.xlim(0, 5)
        |> Plot.ylim(0, 4)
        |> Plot.labs(x: "x", y: "y")
        |> GigSketch.annotate_sketch(
          :arrow,
          [x: 1, y: 1, xend: 4, yend: 3, label: "look"] ++ @flat
        )
        |> svg()

      assert labels(svg) == [{"look", {175.71, 412.01}, "end"}]
      assert [_shaft, _head] = strokes(svg)
    end
  end
end

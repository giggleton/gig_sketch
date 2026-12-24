defmodule GigSketch.BracketTest do
  use ExUnit.Case, async: true

  alias Giggly.Plot

  # The brackets' layer, geom_sketch_bracket/3, and annotate_sketch/3's `:bracket`, drawn by
  # gig_sketch's own geom, `GigSketch.SketchBracket`. Every golden is read from a drawing of
  # ggsketch's, bracket/probe1.R unless named, at 10 in by 8 in on a panel running 0 to 5 across
  # and 0 to 4 up, as these plots are; a change to how a bracket is tipped or labelled moves them.
  # A stroke is compared by its four corners, its two tips' ends and the bracket's ends, since the
  # places between them move with the seed even at roughness 0.

  @rows %{
    "xmin" => [1, 2.5, 0.5],
    "xmax" => [2, 4.5, 4],
    "y" => [3, 3, 1],
    "label" => ["p < 0.05", "n.s.\ntwo lines", nil]
  }
  @mapping %{xmin: :xmin, xmax: :xmax, y: :y, label: :label}
  @flat [roughness: 0, n_passes: 1, seed: 1]

  # The three brackets' corners and point counts, and the labels' places, as ggsketch draws
  # them at its defaults.
  @corners [
    {22, [{183.95, 167.13}, {183.95, 156.09}, {308.79, 156.09}, {308.79, 167.13}]},
    {39, [{371.21, 167.13}, {371.21, 156.09}, {620.89, 156.09}, {620.89, 167.13}]},
    {65, [{121.53, 418.14}, {121.53, 407.1}, {558.47, 407.1}, {558.47, 418.14}]}
  ]
  @labels [
    {"p &lt; 0.05", {246.37, 153.43}},
    {"n.s.", {496.05, 131.97}},
    {"two lines", {496.05, 147.86}}
  ]

  defp brackets(rows, options, mapping \\ @mapping) do
    rows
    |> Plot.new(mapping)
    |> Plot.xlim(0, 5)
    |> Plot.ylim(0, 4)
    |> GigSketch.geom_sketch_bracket(options)
  end

  # A plot drawn at ggsketch's probes' size, 10 in by 8 in.
  defp svg(plot) do
    plot
    |> Giggly.to_svg(width: 960, height: 768)
    |> IO.iodata_to_binary()
  end

  # Each polyline whose style holds `style`, but the panel's white grid lines: its points and
  # style, in the order drawn.
  defp strokes(svg, style \\ "stroke: #000000") do
    ~r/<polyline points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.filter(fn [_points, styled] -> styled =~ style and not (styled =~ "#FFFFFF") end)
    |> Enum.map(fn [points, styled] -> {points(points), styled} end)
  end

  defp points(points) do
    points
    |> String.split()
    |> Enum.map(fn pair ->
      [x, y] = String.split(pair, ",")
      {String.to_float(x), String.to_float(y)}
    end)
  end

  # Each label: its text, place and style, in the order drawn, but the axes' text, set at 8.8 pt
  # and 11 pt.
  defp labels(svg) do
    ~r/<text x='([^']*)' y='([^']*)' text-anchor='middle' style='([^']*)'[^>]*>([^<]*)</
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.reject(fn [_x, _y, style, _text] -> style =~ ~r/font-size: (8\.80|11\.00)px/ end)
    |> Enum.map(fn [x, y, style, text] ->
      {text, {String.to_float(x), String.to_float(y)}, style}
    end)
  end

  defp near?({x, y}, {golden_x, golden_y}),
    do: abs(x - golden_x) < 0.01 and abs(y - golden_y) < 0.01

  # A bracket starts and ends on its tips' ends and passes through its two corners.
  defp cornered?(points, [start, left, right, finish]),
    do:
      near?(List.first(points), start) and near?(List.last(points), finish) and
        Enum.any?(points, fn point -> near?(point, left) end) and
        Enum.any?(points, fn point -> near?(point, right) end)

  defp assert_brackets(svg, golden) do
    drawn = strokes(svg)
    assert length(drawn) == length(golden)

    Enum.zip_with(drawn, golden, fn {points, _style}, {count, corners} ->
      assert length(points) == count
      assert cornered?(points, corners)
    end)
  end

  defp assert_labels(svg, golden) do
    drawn = labels(svg)
    assert length(drawn) == length(golden)

    Enum.zip_with(drawn, golden, fn {text, place, _style}, {golden_text, golden_place} ->
      assert text == golden_text
      assert near?(place, golden_place)
    end)
  end

  describe "the brackets" do
    test "tips each bracket's ends down the page and labels its middle as ggsketch does" do
      svg = @rows |> brackets(@flat) |> svg()
      assert_brackets(svg, @corners)
      assert_labels(svg, @labels)

      assert Enum.all?(strokes(svg), fn {_points, style} -> style =~ "stroke-width: 1.07;" end)

      assert Enum.all?(labels(svg), fn {_text, _place, style} ->
               style =~ ~s(font-size: 11.04px; font-family: "Liberation Sans")
             end)
    end

    # Golden: probe3.R's order.svg: the second bracket, drawn after the first's label, lies over it.
    test "draws each bracket and then its label before the next bracket" do
      rows = %{"xmin" => [1, 1], "xmax" => [3, 3], "y" => [2, 2.1], "label" => ["under", "over"]}

      drawn =
        ~r/<polyline [^>]*stroke: #000000|>(under|over)</
        |> Regex.scan(rows |> brackets(@flat) |> svg())
        |> Enum.map(fn
          [_text, label] -> label
          [_stroke] -> :bracket
        end)

      assert drawn == [:bracket, "under", :bracket, "over"]
    end

    test "takes a family and a group from its own mapping" do
      svg =
        @rows
        |> Map.put("family", ["serif", "serif", "serif"])
        |> Plot.new(@mapping)
        |> GigSketch.geom_sketch_bracket(%{family: :family, group: :family}, @flat)
        |> svg()

      assert [_one, _two, _three] = drawn = labels(svg)

      assert Enum.all?(drawn, fn {_text, _place, style} ->
               style =~ ~r/font-family: [^;]*serif/ and not (style =~ "sans-serif")
             end)
    end

    # Golden: probe1.R's set.svg, tip_length 0.1, label_vjust 1.5 and size 6.
    test "takes its tips' length, its labels' place up or down and their size" do
      svg = @rows |> brackets([tip_length: 0.1, label_vjust: 1.5, size: 6] ++ @flat) |> svg()

      assert_brackets(svg, [
        {32, [{183.95, 211.31}, {183.95, 156.09}, {308.79, 156.09}, {308.79, 211.31}]},
        {49, [{371.21, 211.31}, {371.21, 156.09}, {620.89, 156.09}, {620.89, 211.31}]},
        {75, [{121.53, 462.32}, {121.53, 407.1}, {558.47, 407.1}, {558.47, 462.32}]}
      ])

      assert_labels(svg, [
        {"p &lt; 0.05", {246.37, 173.71}},
        {"n.s.", {496.05, 186.0}},
        {"two lines", {496.05, 210.58}}
      ])

      assert Enum.all?(labels(svg), fn {_text, _place, style} -> style =~ "font-size: 17.07px" end)
    end

    # Golden: probe1.R's reversed.svg: on a reversed y scale the tips still run down the page.
    test "tips its ends down the page on a reversed y scale" do
      svg =
        @rows
        |> Plot.new(@mapping)
        |> Plot.xlim(0, 5)
        |> Plot.scale_y_reverse()
        |> GigSketch.geom_sketch_bracket(@flat)
        |> svg()

      assert_brackets(svg, [
        {22, [{189.62, 543.65}, {189.62, 532.6}, {313.13, 532.6}, {313.13, 543.65}]},
        {39, [{374.88, 543.65}, {374.88, 532.6}, {621.89, 532.6}, {621.89, 543.65}]},
        {65, [{127.87, 41.63}, {127.87, 30.58}, {560.14, 30.58}, {560.14, 41.63}]}
      ])

      assert_labels(svg, [
        {"p &lt; 0.05", {251.37, 529.95}},
        {"n.s.", {498.39, 508.48}},
        {"two lines", {498.39, 524.38}}
      ])
    end

    # Golden: probe1.R's backwards.svg, each xmin past its xmax.
    test "draws a bracket whose xmin lies past its xmax from its xmin's end" do
      svg =
        @rows
        |> brackets(@flat, %{xmin: :xmax, xmax: :xmin, y: :y, label: :label})
        |> svg()

      assert_brackets(
        svg,
        Enum.map(@corners, fn {count, corners} -> {count, Enum.reverse(corners)} end)
      )

      assert_labels(svg, @labels)
    end

    # Golden: probe1.R's missing.svg and probe3.R's missing_xmax.svg.
    test "draws nothing for a row missing its xmin, xmax or y, and no label for an empty one" do
      rows = %{
        "xmin" => [1, nil, 1, 1],
        "xmax" => [2, 3, 2, nil],
        "y" => [3, 2, nil, 2],
        "label" => ["", "b", "c", "d"]
      }

      svg = rows |> brackets(@flat) |> svg()
      assert_brackets(svg, [hd(@corners)])
      assert labels(svg) == []
    end

    # Golden: probe1.R's looks.svg: alpha 0.5, linewidth 1.5, dashed, coloured by y.
    test "draws each bracket and its label in its own colour and alpha, and its own width and line type" do
      svg =
        @rows
        |> brackets(
          [alpha: 0.5, linewidth: 1.5, linetype: :dashed] ++ @flat,
          Map.put(@mapping, :color, {:factor, [:y]})
        )
        |> svg()

      drawn = strokes(svg, "stroke-dasharray")
      assert length(drawn) == 3

      Enum.zip_with(drawn, ["#00BFC4", "#00BFC4", "#F8766D"], fn {_points, style}, color ->
        assert style =~ "stroke-width: 3.20; stroke: #{color}; stroke-opacity: 0.50;"
        assert style =~ "stroke-dasharray: 17.07,17.07"
      end)

      assert Enum.all?(labels(svg), fn {_text, _place, style} ->
               style =~ "fill: #00BFC4; fill-opacity: 0.50"
             end)
    end

    # Golden: probe2.R: a row missing its colour draws nothing to see, one missing its width its
    # label alone. ggsketch stops at the third row, missing its line type, which draws its label
    # alone here; its places and the last row's are worked out as probe1.R's are.
    test "draws a row missing its colour as nothing, and one missing its width or line type as its label" do
      rows = %{
        "xmin" => [1, 1, 1, 1],
        "xmax" => [2, 2, 2, 2],
        "y" => [0.5, 1.5, 2.5, 3.5],
        "label" => ["no colour", "no width", "no line type", "all"],
        "colour" => [nil, "red", "red", "red"],
        "width" => [1, nil, 1, 1],
        "type" => [:solid, :dashed, nil, :solid]
      }

      mapping =
        Map.merge(@mapping, %{color: :colour, linewidth: :width, linetype: :type})

      svg =
        rows
        |> brackets(@flat, mapping)
        |> Plot.scale_color_identity()
        |> Plot.scale_linewidth_identity()
        |> Plot.scale_linetype_identity()
        |> svg()

      assert [{points, style}] = strokes(svg, "stroke: #FF0000")
      assert style =~ "stroke-width: 2.13"

      assert cornered?(points, [
               {183.95, 104.38},
               {183.95, 93.33},
               {308.79, 93.33},
               {308.79, 104.38}
             ])

      assert Enum.map(labels(svg), fn {text, place, _style} -> {text, place} end) == [
               {"no width", {246.37, 341.69}},
               {"no line type", {246.37, 216.18}},
               {"all", {246.37, 90.67}}
             ]
    end

    test "draws as rough and as bowed as ggsketch's brackets unless told" do
      plot = Plot.new(@rows, @mapping)
      told = [roughness: 0.8, bowing: 0.4, n_passes: 2, seed: 1]

      assert plot |> GigSketch.geom_sketch_bracket() |> svg() ==
               plot |> GigSketch.geom_sketch_bracket(told) |> svg()
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), bracket/wander.R, 40 seeds each of a bracket
    # from 2 to 6 at 4 on a panel 0 to 10 by 0 to 8 and a path of the same shape, at its default
    # roughness 0.8 and bowing 0.4: between 2.6 and 5.4 the strokes stray 1.47 pt from the bracket's
    # line on average.
    test "wanders from its line about as far as ggsketch's brackets do" do
      distances =
        for seed <- 1..40,
            {points, _style} <- strokes(wander_svg(seed)),
            {x, y} <- points,
            x > 2.6 * 72 and x < 5.4 * 72,
            do: abs(y - (576 - 4 * 72))

      assert_in_delta Enum.sum(distances) / length(distances), 1.47, 1.47 * 0.2
    end
  end

  defp wander_svg(seed) do
    %{"xmin" => [2], "xmax" => [6], "y" => [4]}
    |> Plot.new(%{xmin: :xmin, xmax: :xmax, y: :y})
    |> Plot.coord_cartesian(xlim: {0, 10}, ylim: {0, 8}, expand: false)
    |> Plot.theme_void()
    |> GigSketch.geom_sketch_bracket(seed: seed)
    |> svg()
  end

  describe "the legend" do
    test "draws no legend unless told" do
      svg =
        @rows
        |> brackets(@flat, Map.put(@mapping, :color, {:factor, [:y]}))
        |> svg()

      refute svg =~ "factor(y)"
    end

    # Golden: probe1.R's legend.svg: each key a wavy line drawn by hand, as the arrow's.
    test "draws each key as a wavy line drawn by hand, as ggsketch does" do
      svg =
        @rows
        |> brackets([show_legend: true] ++ @flat, Map.put(@mapping, :color, {:factor, [:y]}))
        |> svg()

      keys =
        svg
        |> strokes("stroke-width")
        |> Enum.filter(fn {points, _style} -> length(points) == 7 end)

      golden = [
        {"#F8766D", [{670.42, 280.62}, {675.61, 279.76}, {679.06, 281.48}, {684.25, 280.62}]},
        {"#00BFC4", [{670.42, 297.9}, {675.61, 297.04}, {679.06, 298.76}, {684.25, 297.9}]}
      ]

      assert length(keys) == 2

      Enum.zip_with(keys, golden, fn {points, style}, {color, corners} ->
        assert style =~ color
        assert points |> Enum.take_every(2) |> Enum.zip_with(corners, &near?/2) |> Enum.all?()
      end)
    end

    # Golden: probe3.R's key_looks.svg: labels of 6 mm and lines of 1.5 mm, dashed, at alpha 0.5: each
    # key takes the bracket's looks, in a key as big either way as the label and the line together.
    test "draws its keys in the brackets' looks, sized for their label and line" do
      looks = [show_legend: true, size: 6, linewidth: 1.5, alpha: 0.5, linetype: :dashed]

      keys =
        @rows
        |> brackets(looks ++ @flat, Map.put(@mapping, :color, {:factor, [:y]}))
        |> svg()
        |> strokes("stroke-dasharray: 17.07,17.07")
        |> Enum.filter(fn {points, _style} -> length(points) == 7 end)

      golden = [
        {"#F8766D", [{670.82, 278.63}, {677.2, 277.57}, {681.45, 279.69}, {687.83, 278.63}]},
        {"#00BFC4", [{670.82, 299.89}, {677.2, 298.83}, {681.45, 300.95}, {687.83, 299.89}]}
      ]

      assert length(keys) == 2

      Enum.zip_with(keys, golden, fn {points, style}, {color, corners} ->
        assert style =~ "stroke-width: 3.20; stroke: #{color}; stroke-opacity: 0.50;"
        assert points |> Enum.take_every(2) |> Enum.zip_with(corners, &near?/2) |> Enum.all?()
      end)
    end
  end

  describe "annotate_sketch/3" do
    # Golden: probe1.R's annotate.svg, annotate("sketch_bracket", ...) on the panel 0 to 5 by 0 to 4.
    test "draws a bracket and its label placed by values" do
      svg =
        %{"x" => [0], "y" => [0]}
        |> Plot.new(%{})
        |> Plot.xlim(0, 5)
        |> Plot.ylim(0, 4)
        |> GigSketch.annotate_sketch(:bracket, [xmin: 1, xmax: 3, y: 2, label: "ann"] ++ @flat)
        |> svg()

      assert_brackets(svg, [
        {40, [{174.22, 292.64}, {174.22, 281.59}, {428.48, 281.59}, {428.48, 292.64}]}
      ])

      assert_labels(svg, [{"ann", {301.35, 278.93}}])
    end
  end

  describe "refusals" do
    test "refuses a plot that maps no xmin, xmax or y, naming what it needs" do
      for needed <- [:xmin, :xmax, :y] do
        assert_raise ArgumentError,
                     ~r/^GigSketch.geom_sketch_bracket\/3 needs :#{needed},/,
                     fn ->
                       @rows
                       |> Plot.new(Map.delete(@mapping, needed))
                       |> GigSketch.geom_sketch_bracket()
                       |> Giggly.to_svg()
                     end
      end
    end

    test "refuses a tip length or label place that is not a number, and a look it does not take" do
      for option <- [:tip_length, :label_vjust] do
        assert_raise NimbleOptions.ValidationError, ~r/#{option}.*"far"/, fn ->
          brackets(@rows, [{option, "far"}])
        end
      end

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_bracket\/3 cannot use :fill/, fn ->
        @rows |> Plot.new() |> GigSketch.geom_sketch_bracket(Map.put(@mapping, :fill, :y), [])
      end
    end
  end
end

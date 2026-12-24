defmodule GigSketch.RepelTest do
  use ExUnit.Case, async: true

  alias Giggly.Plot

  # The repelled labels' layers, geom_sketch_text_repel/3 and geom_sketch_label_repel/3. Where the
  # labels go is gig_repel's, so these compare against its own drawing of the same labels, given
  # ggsketch's spacing; what is drawn there is compared with ggsketch 2.0.0's drawings, each golden
  # named by the probe it is read from. A stroke's halfway points move with the seed even at
  # roughness 0, so its ends and corners are compared.

  @notes %{
    "x" => [2, 2.05, 7, 7.05],
    "y" => [4, 4, 4, 4],
    "name" => ["one label", "two", "a longer label", "four"],
    "kind" => ["a", "b", "a", "b"]
  }
  @lone %{"x" => [4], "y" => [4], "name" => ["alone"]}
  @flat [roughness: 0, n_passes: 1]
  # ggsketch's spacing in gig_repel's options, and its text's size.
  @spacing [point_padding: 0.25, min_segment_length: 0.3, seed: 1, size: 3.88]

  defp drawn(layer, options, rows \\ @notes, looks \\ %{}) do
    rows
    |> Plot.new(Map.merge(%{x: :x, y: :y, label: :name}, looks))
    |> Plot.xlim(0, 10)
    |> Plot.ylim(0, 8)
    |> Plot.scale_color_identity()
    |> layer.(options)
    |> Giggly.to_svg(width: 960, height: 768)
    |> IO.iodata_to_binary()
  end

  defp text(plot, options), do: GigSketch.geom_sketch_text_repel(plot, options)
  defp label(plot, options), do: GigSketch.geom_sketch_label_repel(plot, options)

  # Each polyline or polygon, its points and style, in the order drawn, the panel's grid and axes
  # left out.
  defp shapes(svg, element) do
    ~r/<#{element} points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.reject(fn [_points, style] -> style =~ ~r/stroke: #(FFFFFF|333333)/ end)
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

  # The leaders' strokes, each of a few points, and the boxes' outlines, each of many.
  defp leaders(svg), do: Enum.filter(shapes(svg, "polyline"), &short?/1)
  defp outlines(svg), do: Enum.reject(shapes(svg, "polyline"), &short?/1)
  defp short?({points, _style}), do: length(points) < 5

  defp ends({points, _style}), do: {List.first(points), List.last(points)}

  # gig_repel's segments, each its ends.
  defp segments(svg) do
    ~r/<line x1='([^']*)' y1='([^']*)' x2='([^']*)' y2='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn places ->
      [from_x, from_y, to_x, to_y] = Enum.map(places, &String.to_float/1)
      {{from_x, from_y}, {to_x, to_y}}
    end)
  end

  # Each label's text and place.
  defp labels(svg) do
    ~r/<text x='([^']*)' y='([^']*)'[^>]*>([^<]*[a-z])</
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [x, y, text] -> {text, {String.to_float(x), String.to_float(y)}} end)
    |> Enum.reject(fn {text, _place} -> text in ["x", "y", "kind"] end)
  end

  defp extent(points) do
    {xs, ys} = Enum.unzip(points)
    {Enum.min(xs), Enum.min(ys), Enum.max(xs), Enum.max(ys)}
  end

  defp near?({x, y}, {other_x, other_y}, within \\ 0.02),
    do: abs(x - other_x) <= within and abs(y - other_y) <= within

  defp same_ends?({from, to}, {other_from, other_to}),
    do: near?(from, other_from) and near?(to, other_to)

  describe "the layout" do
    test "puts text and its leaders where gig_repel does, at ggsketch's spacing" do
      sketched = drawn(&text/2, @flat)
      moved = drawn(&GigRepel.geom_text_repel/2, [box_padding: 0.5] ++ @spacing)

      assert labels(sketched) == labels(moved)
      assert [_one, _two, _three, _four] = leaders = Enum.map(leaders(sketched), &ends/1)
      assert Enum.all?(Enum.zip_with(leaders, segments(moved), &same_ends?/2))
    end

    test "puts labels and their leaders where gig_repel does, at ggsketch's spacing" do
      sketched = drawn(&label/2, @flat)
      options = [box_padding: 0.6, label_padding: {0.09, :in}] ++ @spacing
      moved = drawn(&GigRepel.geom_label_repel/2, options)

      assert labels(sketched) == labels(moved)
      assert [_one, _two, _three, _four] = leaders = Enum.map(leaders(sketched), &ends/1)
      assert Enum.all?(Enum.zip_with(leaders, segments(moved), &same_ends?/2))
    end

    test "is seeded by seed:, as the strokes are" do
      for layer <- [&text/2, &label/2] do
        first = drawn(layer, seed: 1)
        second = drawn(layer, seed: 2)
        assert first == drawn(layer, [])
        refute labels(first) == labels(second)
        refute leaders(first) == leaders(second)
      end
    end
  end

  describe "the strokes" do
    test "draw each leader and box by hand, twice, over a solid white fill" do
      svg = drawn(&label/2, [])
      assert Enum.count(leaders(svg)) == 8
      assert Enum.count(outlines(svg)) == 8

      assert [{_points, fill} | _rest] = fills = shapes(svg, "polygon")
      assert Enum.count(fills) == 4
      assert fill =~ "stroke: none; fill: #FFFFFF"

      for {_points, style} <- shapes(svg, "polyline") do
        assert style =~ "stroke-width: 0.85; stroke: #000000"
      end
    end

    test "sketch no box round bare text" do
      svg = drawn(&text/2, [])
      assert Enum.count(leaders(svg)) == 8
      assert outlines(svg) == []
      assert shapes(svg, "polygon") == []
    end

    test "take roughness:, bowing: and n_passes:" do
      for layer <- [&text/2, &label/2] do
        once = drawn(layer, n_passes: 1)
        assert Enum.count(leaders(once)) == 4
        refute leaders(once) == leaders(drawn(layer, n_passes: 1, roughness: 2))
        refute leaders(once) == leaders(drawn(layer, n_passes: 1, bowing: 4))
        assert once == drawn(layer, n_passes: 1, roughness: 1, bowing: 0.6)
      end
    end

    # The same text twice, far apart: neither box is the other moved.
    test "wobble each label its own way" do
      rows = %{"x" => [2, 8], "y" => [4, 4], "name" => ["same", "same"]}
      [{first, _look}, {second, _same}] = outlines(drawn(&label/2, [n_passes: 1], rows))
      {left, top, _right, _bottom} = extent(first)
      {other_left, other_top, _other_right, _other_bottom} = extent(second)
      moved = Enum.map(first, fn {x, y} -> {x - left + other_left, y - top + other_top} end)

      refute Enum.all?(Enum.zip_with(moved, second, fn one, other -> near?(one, other, 0.05) end))
    end

    test "draw every leader under every box" do
      svg = drawn(&label/2, [])

      counts =
        ~r/<(polyline|polygon) points='([^']*)' style='([^']*)'/
        |> Regex.scan(svg, capture: :all_but_first)
        |> Enum.reject(fn [_element, _points, style] -> style =~ ~r/stroke: #(FFFFFF|333333)/ end)
        |> Enum.map(fn [element, points, _style] ->
          if element == "polyline" and length(points(points)) < 5, do: :leader, else: :box
        end)
        |> Enum.dedup()

      assert counts == [:leader, :box]
    end
  end

  describe "a label's box" do
    # Golden: ggsketch's "alone" (probe1, label_one): a box 39.97 by 20.55 points, 6.48 past its
    # text on every side, its bottom right corner's rounding starting 13.99 right of its text's
    # middle on its bottom edge. Moved by the padding, the corners' default share or the text's
    # size.
    test "is as big and as round as ggsketch's" do
      svg = drawn(&label/2, @flat, @lone)
      assert [{outline, _style}] = outlines(svg)
      assert [{"alone", {text_x, baseline}}] = labels(svg)
      {left, top, right, bottom} = extent(outline)

      assert_in_delta right - left, 39.97, 0.02
      assert_in_delta bottom - top, 20.55, 0.02
      assert_in_delta bottom - baseline, 6.48, 0.02
      assert Enum.any?(outline, fn place -> near?(place, {text_x + 13.99, bottom}) end)
    end

    test "is square at a corner_radius: of 0, turned with its label" do
      options = [box_padding: 0.6, label_padding: {0.09, :in}, angle: 30] ++ @spacing
      moved = drawn(&GigRepel.geom_label_repel/2, [label_r: 0] ++ options, @lone)
      svg = drawn(&label/2, [corner_radius: 0, angle: 30] ++ @flat, @lone)
      [{outline, _style}] = outlines(svg)
      [{corners, _look}] = shapes(moved, "polygon")

      for corner <- corners, do: assert(Enum.any?(outline, fn place -> near?(place, corner) end))
      assert near?(Enum.at(outline, 0), Enum.at(outline, -1))
    end

    test "is rounded along its own sides where it is turned" do
      square = drawn(&label/2, [corner_radius: 0, angle: 90] ++ @flat, @lone)
      round = drawn(&label/2, [corner_radius: 1, angle: 90] ++ @flat, @lone)
      [{corners, _style}] = outlines(square)
      [{outline, _look}] = outlines(round)
      {left, top, right, bottom} = extent(corners)
      {across, up} = {(right - left) / 2, (bottom - top) / 2}

      assert up > across

      # Each fifth of a corner's quarter ends on the ellipse; halfway points lie just inside it.
      for {x, y} <- outline do
        share = ((x - left - across) / across) ** 2 + ((y - top - up) / up) ** 2
        assert_in_delta share, 1.0, 0.03
      end
    end

    test "takes the label's looks: fill, linewidth, linetype and the colours of its parts" do
      options = [
        fill: "gold",
        linewidth: 1,
        linetype: :dashed,
        border_colour: "blue",
        text_colour: "red"
      ]

      svg = drawn(&label/2, options)
      [{_points, fill} | _fills] = shapes(svg, "polygon")
      [{_outline, border} | _outlines] = outlines(svg)

      assert fill =~ "fill: #FFD700"
      assert border =~ "stroke-width: 2.13; stroke: #0000FF; stroke-dasharray"
      assert svg =~ ~r"<text [^>]*fill: #FF0000;[^>]*>two</text>"
      assert Enum.all?(leaders(svg), fn {_points, style} -> style =~ "stroke: #000000" end)
    end
  end

  describe "the leaders" do
    test "take their own colour, line type, width, opacity and arrowheads" do
      options = [
        segment_color: "red",
        segment_linetype: :dashed,
        segment_linewidth: 1,
        segment_alpha: 0.5
      ]

      for layer <- [&text/2, &label/2] do
        for {_points, style} <- leaders(drawn(layer, options)) do
          assert style =~ "stroke-width: 2.13; stroke: #FF0000; stroke-opacity: 0.50"
          assert style =~ "stroke-dasharray"
        end

        # A head is a stroke of three points beside each leader's.
        plain = Enum.count(leaders(drawn(layer, @flat)))
        assert Enum.count(leaders(drawn(layer, [arrow: true] ++ @flat))) == 2 * plain
      end
    end

    test "are left out below min_segment_length:" do
      for layer <- [&text/2, &label/2] do
        assert leaders(drawn(layer, min_segment_length: 100)) == []
      end
    end
  end

  describe "the looks" do
    # Golden: ggsketch's label at an alpha of 0.5 (probe1, label_look): its fill, its outline, its
    # leader and its text all half as opaque.
    test "fade a whole label by its alpha, not its fill alone" do
      svg = drawn(&label/2, alpha: 0.5, colour: "red")

      for {_points, style} <- leaders(svg) ++ outlines(svg),
          do: assert(style =~ "stroke: #FF0000; stroke-opacity: 0.50")

      for {_points, style} <- shapes(svg, "polygon"),
          do: assert(style =~ "fill: #FFFFFF; fill-opacity: 0.50")

      assert svg =~ ~r"<text [^>]*fill: #FF0000; fill-opacity: 0.50;[^>]*>two</text>"
    end

    test "are opaque unless told" do
      for layer <- [&text/2, &label/2],
          {_points, style} <- shapes(drawn(layer, []), "polyline") do
        assert style == "stroke-width: 0.85; stroke: #000000; fill: none;"
      end
    end

    test "draw only the fill of a label whose colour is :none, and nothing of such text" do
      labelled = drawn(&label/2, colour: :none)
      assert Enum.count(shapes(labelled, "polygon")) == 4
      assert shapes(labelled, "polyline") == []

      assert shapes(drawn(&text/2, colour: :none), "polyline") == []
    end

    test "keep a colour's own alpha where a label has none" do
      svg = drawn(&label/2, colour: "#FF000080")
      [{_points, border} | _outlines] = outlines(svg)
      assert border =~ "stroke: #FF0000; stroke-opacity: 0.50"
    end

    # Golden: ggsketch's label missing its colour (probe4): its box's fill and nothing else.
    test "draw only the fill of a label missing its colour" do
      rows = Map.put(@notes, "ink", ["red", nil, "blue", "black"])
      svg = drawn(&label/2, @flat, rows, %{color: :ink})

      assert Enum.count(shapes(svg, "polygon")) == 4
      assert Enum.count(outlines(svg)) == 3
      assert Enum.count(leaders(svg)) == 3
      assert svg =~ ~r"<text [^>]*fill: none;[^>]*>two</text>"
    end
  end

  describe "the legend" do
    defp keyed(layer, options) do
      svg =
        @notes
        |> Plot.new(%{x: :x, y: :y, label: :name, colour: :kind})
        |> layer.(options)
        |> Giggly.to_svg()
        |> IO.iodata_to_binary()

      Enum.filter(shapes(svg, "polyline"), fn {points, _style} -> length(points) == 7 end)
    end

    test "draws no keys unless show_legend: asks" do
      for layer <- [&text/2, &label/2] do
        assert keyed(layer, @flat) == []
        assert Enum.count(keyed(layer, [show_legend: true] ++ @flat)) == 2
      end
    end

    # Goldens: ggsketch's keys (probe3): a wavy line whose bends lie these far from its start, and
    # as wide; then at a size of 12, a width of 2 and an alpha of 0.5. Moved by how a key is sized.
    test "draws ggsketch's wavy keys, sized by the label and as wide as its lines" do
      small = [{0.0, 0.0}, {5.19, -0.86}, {8.64, 0.87}, {13.83, 0.0}]
      big = [{0.0, 0.0}, {11.91, -1.98}, {19.84, 1.98}, {31.75, 0.0}]
      grown = [size: 12, alpha: 0.5]

      for {layer, options, bends, look} <- [
            {&text/2, [], small, "stroke-width: 0.85; stroke: #F8766D; fill"},
            {&label/2, [], small, "stroke-width: 0.85; stroke: #F8766D; fill"},
            {&text/2, [segment_linewidth: 2] ++ grown, big,
             "stroke-width: 4.27; stroke: #F8766D; stroke-opacity: 0.50"},
            {&label/2, [linewidth: 2] ++ grown, big,
             "stroke-width: 4.27; stroke: #F8766D; stroke-opacity: 0.50"}
          ] do
        [{points, style} | _keys] = keyed(layer, [show_legend: true] ++ options ++ @flat)
        [{start_x, start_y} | _others] = points

        found =
          points |> Enum.take_every(2) |> Enum.map(fn {x, y} -> {x - start_x, y - start_y} end)

        assert Enum.all?(Enum.zip_with(found, bends, &near?/2))
        assert style =~ look
      end
    end

    test "draws a key missing its colour in none, and counts a missing size or width as 0" do
      module = GigSketch.SketchLabelRepel
      geom = [] |> NimbleOptions.validate!(module.options()) |> module.new()
      key = %{color: nil, alpha: nil, size: 25.4, linewidth: 25.4, linetype: {}}

      assert [%{color: :none, opacity: +0.0}] = module.draw_key(geom, key, nil)
      assert module.key_size(geom, key, nil) == {144.0, 144.0}
      assert module.key_size(geom, %{key | size: nil}, nil) == {72.0, 72.0}
      assert module.key_size(geom, %{key | linewidth: :nan}, nil) == {72.0, 72.0}
    end

    test "dashes text's keys as its leaders and a label's as its border" do
      dashed = [show_legend: true] ++ @flat
      [{_points, text} | _texts] = keyed(&text/2, [segment_linetype: :dashed] ++ dashed)
      [{_line, label} | _labels] = keyed(&label/2, [linetype: :dashed] ++ dashed)
      [{_wave, solid} | _solids] = keyed(&label/2, [segment_linetype: :dashed] ++ dashed)

      assert text =~ "stroke-dasharray"
      assert label =~ "stroke-dasharray"
      refute solid =~ "stroke-dasharray"
    end
  end

  describe "the options" do
    test "refuse what they cannot take, naming it" do
      for {layer, options, named} <- [
            {&label/2, [corner_radius: 1.5], "corner_radius"},
            {&label/2, [label_r: 2], "label_r"},
            {&text/2, [corner_radius: 0.5], "corner_radius"},
            {&text/2, [roughness: -1], "roughness"},
            {&text/2, [fill_style: :hachure], "fill_style"},
            {&text/2, [box_padding: -1], "box_padding"}
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/#{named}/, fn -> drawn(layer, options) end
      end
    end

    test "need a label, naming the function" do
      plot = Plot.new(@notes, %{x: :x, y: :y})

      for {layer, function} <- [
            {&text/2, "geom_sketch_text_repel/3"},
            {&label/2, "geom_sketch_label_repel/3"}
          ] do
        assert_raise ArgumentError, ~r"GigSketch.#{function}.*label"s, fn ->
          plot |> layer.([]) |> Giggly.to_svg()
        end
      end
    end

    test "check each label's looks as text checks them" do
      rows = Map.put(@notes, "turn", ["up", "up", "down", "down"])

      for layer <- [&text/2, &label/2] do
        assert_raise ArgumentError, ~r/angle is a number of degrees/, fn ->
          drawn(layer, [], rows, %{angle: :turn})
        end
      end
    end

    test "take a mapping of the layer's own" do
      plot = Plot.new(@notes, %{x: :x, y: :y})

      for layer <- [&GigSketch.geom_sketch_text_repel/3, &GigSketch.geom_sketch_label_repel/3] do
        svg = plot |> layer.(%{label: :name}, []) |> Giggly.to_svg() |> IO.iodata_to_binary()
        assert Enum.count(labels(svg)) == 4
      end
    end
  end
end

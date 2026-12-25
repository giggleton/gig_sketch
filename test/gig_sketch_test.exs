defmodule GigSketchTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot
  alias GigSketch.{Sketch, SketchGeom}

  doctest GigSketch

  @groups %{
    "x" => ["a", "b", "c", "a", "b", "c"],
    "y" => [3.0, 5.0, 2.0, 1.0, 2.0, 4.0],
    "g" => ["p", "p", "p", "q", "q", "q"]
  }

  @positions [:x, :xmin, :xmax, :y, :ymin, :ymax, :group]

  defp svg(plot) do
    plot
    |> Giggly.to_svg()
    |> IO.iodata_to_binary()
  end

  @measured [
    :axis_title,
    :axis_text,
    :axis_ticks,
    :panel_border,
    :panel_grid_major,
    :panel_grid_minor,
    :plot_title,
    :plot_subtitle,
    :plot_caption
  ]

  # The sizes, widths and margins a theme's elements set, a replacing element's as one adding to
  # what it inherits.
  defp measures(theme, elements \\ @measured) do
    Map.new(elements, fn element ->
      look =
        case Map.fetch!(theme.settings, element) do
          {:replace, look} -> look
          look -> look
        end

      {element, Map.take(look, [:size, :linewidth, :margin, :hjust])}
    end)
  end

  # How many corners each polygon of a drawing filled `fill` has, in the order drawn.
  defp corner_counts(plot, fill) do
    ~r/<polygon points='([^']*)' style='[^']*fill: #{fill};/
    |> Regex.scan(svg(plot), capture: :all_but_first)
    |> Enum.map(fn [points] -> length(String.split(points)) end)
  end

  defp positions(plot) do
    frame = Giggly.layer_data(plot)
    present = @positions -- (@positions -- DataFrame.names(frame))
    Map.new(present, fn column -> {column, DataFrame.pull(frame, column)} end)
  end

  describe "the layers' rows" do
    # The bars are set up by Giggly's bar geom: stacked unless told otherwise, as ggsketch stacks.
    test "geom_sketch_col/3 sets its bars up as geom_col/3 stacks them" do
      plot = Plot.new(@groups, %{x: :x, y: :y, fill: :g})

      assert positions(GigSketch.geom_sketch_col(plot)) ==
               positions(Plot.geom_col(plot, position: :stack))
    end

    # The bars have a width of their own, so a dodge needs none given, as ggsketch's do.
    test "geom_sketch_col/3 takes another position" do
      plot = Plot.new(@groups, %{x: :x, y: :y, fill: :g})

      assert positions(GigSketch.geom_sketch_col(plot, position: :dodge)) ==
               positions(Plot.geom_col(plot, position: :dodge))
    end

    test "geom_sketch_bar/3 counts its bars as geom_bar/3 does" do
      plot = Plot.new(@groups, %{x: :x, fill: :g})
      assert positions(GigSketch.geom_sketch_bar(plot)) == positions(Plot.geom_bar(plot))
    end

    # ggsketch's layer functions each take `stat`, their own unless given; each stat here gives
    # rows the layer's own would not, counted bars, uncounted bars, one point per place.
    test "each layer takes a stat in place of its own, as Giggly's geoms take one" do
      valued = Plot.new(@groups, %{x: :x, y: :y})
      counted = Plot.new(@groups, %{x: :x})
      repeated = Plot.new(%{"x" => [1, 1, 2], "y" => [1, 1, 3]}, %{x: :x, y: :y})

      assert positions(GigSketch.geom_sketch_col(counted, stat: :count)) ==
               positions(Plot.geom_col(counted, stat: :count, position: :stack))

      # Counting writes each bar's width, so it takes the width given as its own.
      assert positions(GigSketch.geom_sketch_col(counted, stat: :count, width: 0.4)) ==
               positions(Plot.geom_col(counted, stat: :count, width: 0.4, position: :stack))

      assert positions(GigSketch.geom_sketch_bar(valued, stat: :identity)) ==
               positions(Plot.geom_bar(valued, stat: :identity))

      assert positions(GigSketch.geom_sketch_point(repeated, stat: :unique)) ==
               positions(Plot.geom_point(repeated, stat: :unique))
    end

    test "a bar's width: is every bar's, as geom_col/3 takes it" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      assert positions(GigSketch.geom_sketch_col(plot, width: 0.4)) ==
               positions(Plot.geom_col(plot, width: 0.4, position: :stack))

      counted = Plot.new(@groups, %{x: :x})

      assert positions(GigSketch.geom_sketch_bar(counted, width: 0.4)) ==
               positions(Plot.geom_bar(counted, width: 0.4))
    end

    test "geom_sketch_rect/3 places its rectangles as geom_rect/3 does" do
      corners = %{
        "left" => [1.0, 4.0],
        "right" => [2.0, 6.0],
        "bottom" => [0.0, 1.0],
        "top" => [3.0, 2.0]
      }

      plot = Plot.new(corners, %{xmin: :left, xmax: :right, ymin: :bottom, ymax: :top})
      assert positions(GigSketch.geom_sketch_rect(plot)) == positions(Plot.geom_rect(plot))
    end

    test "geom_sketch_polygon/3 keeps each group's corners in order, as geom_polygon/3 does" do
      corners = %{
        "x" => [0.0, 2.0, 1.0, 5.0, 6.0, 5.5],
        "y" => [0.0, 0.0, 2.0, 1.0, 1.0, 3.0],
        "shape" => ["p", "p", "p", "q", "q", "q"]
      }

      plot = Plot.new(corners, %{x: :x, y: :y, group: :shape})
      assert positions(GigSketch.geom_sketch_polygon(plot)) == positions(Plot.geom_polygon(plot))
    end

    test "each layer takes a mapping alone, or its options without one" do
      corners = %{"x" => [0.0, 2.0, 1.0], "y" => [0.0, 0.0, 2.0], "w" => [1.0, 2.0, 3.0]}
      plot = Plot.new(corners, %{x: :x, y: :y})

      for function <- [
            &GigSketch.geom_sketch_col/3,
            &GigSketch.geom_sketch_polygon/3,
            &GigSketch.geom_sketch_line/3,
            &GigSketch.geom_sketch_path/3,
            &GigSketch.geom_sketch_point/3
          ] do
        assert positions(function.(plot, [n_passes: 1], [])) ==
                 positions(function.(plot, %{}, n_passes: 1))

        assert positions(function.(plot, %{}, [])) == positions(function.(plot, %{}, n_passes: 2))

        assert positions(function.(plot, %{group: :w}, [])) ==
                 positions(function.(plot, %{group: :w}, n_passes: 2))
      end

      rectangles = Plot.new(corners, %{xmin: :x, xmax: :w, ymin: :y, ymax: :w})

      assert positions(GigSketch.geom_sketch_rect(rectangles)) ==
               positions(GigSketch.geom_sketch_rect(rectangles, %{}, n_passes: 2))

      for {alone, given} <- [
            {&GigSketch.geom_sketch_col/1, &GigSketch.geom_sketch_col/3},
            {&GigSketch.geom_sketch_polygon/1, &GigSketch.geom_sketch_polygon/3},
            {&GigSketch.geom_sketch_line/1, &GigSketch.geom_sketch_line/3},
            {&GigSketch.geom_sketch_path/1, &GigSketch.geom_sketch_path/3},
            {&GigSketch.geom_sketch_point/1, &GigSketch.geom_sketch_point/3}
          ] do
        assert positions(alone.(plot)) == positions(given.(plot, %{}, n_passes: 2))
      end

      assert positions(GigSketch.geom_sketch_rect(rectangles, n_passes: 1)) ==
               positions(GigSketch.geom_sketch_rect(rectangles, %{}, n_passes: 1))

      assert positions(GigSketch.geom_sketch_rect(rectangles, %{group: :w})) ==
               positions(GigSketch.geom_sketch_rect(rectangles, %{group: :w}, n_passes: 2))
    end

    test "a bar's width: is every bar's, over a width the mapping gives" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      assert positions(GigSketch.geom_sketch_col(plot, %{width: 0.9}, width: 0.4)) ==
               positions(GigSketch.geom_sketch_col(plot, width: 0.4))
    end

    test "geom_sketch_line/3 puts each group's rows in order of x, as geom_line/3 does" do
      shuffled = %{"x" => [3.0, 1.0, 2.0], "y" => [1.0, 2.0, 3.0]}
      plot = Plot.new(shuffled, %{x: :x, y: :y})
      assert positions(GigSketch.geom_sketch_line(plot)) == positions(Plot.geom_line(plot))
    end
  end

  describe "the layers' looks" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), each geom's default_aes: a filled mark's
    # black outline 0.5 mm wide round a grey65 fill, a line's and a point's black.
    test "a filled mark defaults to a black outline round a grey65 fill" do
      frame =
        @groups |> Plot.new(%{x: :x, y: :y}) |> GigSketch.geom_sketch_col() |> Giggly.layer_data()

      assert {DataFrame.pull(frame, :color), DataFrame.pull(frame, :fill),
              DataFrame.pull(frame, :linewidth)} ==
               {List.duplicate("#000000", 6), List.duplicate("#A6A6A6", 6),
                List.duplicate(0.5, 6)}
    end

    test "a line and a point default to black" do
      plot = Plot.new(%{"x" => [1.0, 2.0], "y" => [1.0, 2.0]}, %{x: :x, y: :y})

      for layer <- [GigSketch.geom_sketch_line(plot), GigSketch.geom_sketch_point(plot)] do
        assert layer |> Giggly.layer_data() |> DataFrame.pull(:color) == ["#000000", "#000000"]
      end

      # Only the colour: a line keeps the width, and a point the fill, Giggly's own take.
      assert plot
             |> GigSketch.geom_sketch_line()
             |> Giggly.layer_data()
             |> DataFrame.pull(:linewidth) ==
               plot |> Plot.geom_line() |> Giggly.layer_data() |> DataFrame.pull(:linewidth)

      assert plot |> GigSketch.geom_sketch_point() |> Giggly.layer_data() |> DataFrame.pull(:fill) ==
               plot |> Plot.geom_point() |> Giggly.layer_data() |> DataFrame.pull(:fill)
    end
  end

  describe "the layers' options" do
    test "a line, a path or a point refuses the fill's options" do
      plot = Plot.new(%{"x" => [1.0, 2.0], "y" => [1.0, 2.0]}, %{x: :x, y: :y})

      for add <- [
            &GigSketch.geom_sketch_line/2,
            &GigSketch.geom_sketch_path/2,
            &GigSketch.geom_sketch_point/2
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:fill_style\]/, fn ->
          add.(plot, fill_style: :solid)
        end
      end
    end

    test "a point refuses bowing:, since its loops do not bow" do
      plot = Plot.new(%{"x" => [1.0], "y" => [1.0]}, %{x: :x, y: :y})

      assert_raise NimbleOptions.ValidationError, ~r/bowing/, fn ->
        GigSketch.geom_sketch_point(plot, bowing: 2)
      end
    end

    # Giggly takes any number as a bar's width, as R does, and checks it; a plugin's bar takes
    # Giggly's, so gig_sketch refuses none of its own.
    test "a bar takes any width geom_col/3 takes" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      for width <- [0, -1] do
        assert positions(GigSketch.geom_sketch_col(plot, width: width)) ==
                 positions(Plot.geom_col(plot, width: width, position: :stack))
      end
    end

    test "the sketch takes the hand's and the fill's options, lengths in millimetres" do
      options = [
        roughness: 2,
        bowing: 3,
        n_passes: 1,
        seed: 7,
        fill_style: :cross_hatch,
        hachure_angle: 30,
        hachure_gap: 25.4,
        fill_weight: 0.5,
        corner_radius: 0.25
      ]

      sketch = SketchGeom.sketch(options)

      assert %{sketch | fill_weight: :checked} == %Sketch{
               roughness: 2,
               bowing: 3,
               passes: 1,
               seed: 7,
               fill_style: :cross_hatch,
               hachure_angle: 30,
               hachure_gap: 72.0,
               fill_weight: :checked,
               corner_radius: 0.25
             }

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe 6: fill_weight 0.5 draws hachure
      # lines 1.07 points wide, a line width in R's millimetres.
      assert_in_delta sketch.fill_weight, 1.067, 0.001
      assert_in_delta SketchGeom.sketch(fill_weight: 1.5).fill_weight, 3 * 1.067, 0.003
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), geom_sketch_col()'s formals: rough and
    # bowed 1, two passes, hachure at 45° in lines 0.5 mm wide, the gap chosen by the mark's size.
    test "a filled mark's sketch takes ggsketch's defaults" do
      options = NimbleOptions.validate!([], GigSketch.SketchBar.options())

      assert %{SketchGeom.sketch(options) | fill_weight: :checked} == %Sketch{
               roughness: 1,
               bowing: 1,
               passes: 2,
               seed: 1,
               fill_style: :hachure,
               hachure_angle: 45,
               hachure_gap: :auto,
               fill_weight: :checked
             }

      assert_in_delta SketchGeom.sketch(options).fill_weight, 1.067, 0.001
    end

    test "a filled mark takes each fill style and a gap in millimetres" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      for style <- [
            :hachure,
            :cross_hatch,
            :dots,
            :dashed,
            :zigzag,
            :zigzag_line,
            :stipple,
            :pencil_shade,
            :scribble,
            :watercolor,
            :solid
          ] do
        assert %Plot{} = GigSketch.geom_sketch_col(plot, fill_style: style, hachure_gap: 0.5)
      end
    end

    test "refuses a sketch option out of its range, naming the value" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      for {option, value} <- [
            roughness: -1,
            bowing: :lots,
            fill_weight: -0.5,
            hachure_angle: "45",
            hachure_gap: 0,
            hachure_gap: :wide,
            corner_radius: -0.1,
            corner_radius: 1.5,
            corner_radius: "1"
          ] do
        named = ~r/#{inspect(option)} option: .*got: #{Regex.escape(inspect(value))}$/

        assert_raise NimbleOptions.ValidationError, named, fn ->
          GigSketch.geom_sketch_col(plot, [{option, value}])
        end
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1): geom_sketch_col(), _bar(), _histogram(),
    # _rect(), _tile() and _bin_2d() take corner_radius, 0 by default; its other layers ignore it.
    test "a bar, a rectangle or a tile takes corner_radius:, 0 to 1, and no other mark does" do
      bars = Plot.new(@groups, %{x: :x, y: :y})
      boxes = Plot.new(%{"a" => [0.0], "b" => [1.0]}, %{xmin: :a, xmax: :b, ymin: :a, ymax: :b})
      tiles = Plot.new(%{"x" => [1.0], "y" => [1.0]}, %{x: :x, y: :y})

      for {plot, add} <- [
            {bars, &GigSketch.geom_sketch_col/2},
            {Plot.new(@groups, %{x: :x}), &GigSketch.geom_sketch_bar/2},
            {Plot.new(%{"x" => [1.0, 2.0]}, %{x: :x}), &GigSketch.geom_sketch_histogram/2},
            {boxes, &GigSketch.geom_sketch_rect/2},
            {tiles, &GigSketch.geom_sketch_tile/2},
            {tiles, &GigSketch.geom_sketch_bin_2d/2}
          ],
          share <- [0, 0.5, 1] do
        assert %Plot{} = add.(plot, corner_radius: share)
      end

      for {sketched, default} <- [
            {GigSketch.SketchBar, 0},
            {GigSketch.SketchRect, 0},
            {GigSketch.SketchTile, 0}
          ] do
        assert Keyword.fetch!(sketched.options(), :corner_radius)[:default] == default
      end

      for add <- [
            &GigSketch.geom_sketch_polygon/2,
            &GigSketch.geom_sketch_area/2,
            &GigSketch.geom_sketch_line/2
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:corner_radius\]/, fn ->
          add.(bars, corner_radius: 0.5)
        end
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe5.R and q2.R: these layers take
    # `medium`; its other layers of lines ignore it, with a warning.
    test "a layer of lines or paths takes medium:, and no other mark does" do
      points = Plot.new(%{"x" => [1.0, 2.0, 3.0], "y" => [2.0, 1.0, 3.0]}, %{x: :x, y: :y})

      for add <- [
            &GigSketch.geom_sketch_line/2,
            &GigSketch.geom_sketch_path/2,
            &GigSketch.geom_sketch_step/2,
            &GigSketch.geom_sketch_segment/2,
            &GigSketch.geom_sketch_spoke/2,
            &GigSketch.geom_sketch_freqpoly/2,
            fn plot, options ->
              GigSketch.geom_sketch_function(plot, [fun: &:math.sin/1] ++ options)
            end,
            &GigSketch.geom_sketch_contour/2,
            &GigSketch.geom_sketch_density_2d/2,
            &GigSketch.geom_sketch_qq_line/2,
            &GigSketch.geom_sketch_quantile/2
          ] do
        for medium <- [:pen, :brush, :spray],
            do: assert(%Plot{} = add.(points, medium: medium))

        assert_raise NimbleOptions.ValidationError, ~r/:medium option.*got: :biro/, fn ->
          add.(points, medium: :biro)
        end
      end

      for add <- [
            &GigSketch.geom_sketch_curve/2,
            &GigSketch.geom_sketch_smooth/2,
            &GigSketch.geom_sketch_abline/2,
            &GigSketch.geom_sketch_hline/2,
            &GigSketch.geom_sketch_vline/2,
            &GigSketch.geom_sketch_rug/2,
            &GigSketch.geom_sketch_errorbar/2,
            &GigSketch.geom_sketch_linerange/2,
            &GigSketch.geom_sketch_point/2,
            &GigSketch.geom_sketch_area/2
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:medium\]/, fn ->
          add.(points, medium: :ink)
        end
      end
    end

    # A pen's stroke is a line; a medium's a filled shape without an outline, and its opacity the
    # medium's times the layer's: a pencil's 0.25 at an alpha of 0.4.
    test "medium: draws a layer's lines and its legend's keys in it, the pen by default" do
      plot =
        Plot.new(
          %{"x" => [1, 2, 1, 2], "y" => [1, 2, 2, 1], "g" => ["a", "a", "b", "b"]},
          %{x: :x, y: :y, color: :g}
        )

      ribbons = fn options ->
        svg = plot |> GigSketch.geom_sketch_line(options) |> svg()

        length(
          Regex.scan(~r/<polygon [^>]*stroke: none; fill: #[0-9A-F]{6}; fill-opacity: 0.10/, svg)
        )
      end

      # Two lines and their two keys, three strokes each.
      assert ribbons.(medium: :pencil, alpha: 0.4) == 12
      assert ribbons.(medium: :pencil, alpha: 0.4, show_legend: false) == 6
      assert ribbons.(alpha: 0.4) == 0

      assert plot |> GigSketch.geom_sketch_line() |> svg() ==
               plot |> GigSketch.geom_sketch_line(medium: :pen) |> svg()
    end

    # Level lines, their legend below them, are as long with a legend as without. A key's line is 0.8
    # of its 17.28 points long, so 42 dots.
    test "a legend's key is sprayed as its line is" do
      plot =
        %{"x" => [1, 2, 1, 2], "y" => [1, 1, 2, 2], "g" => ["a", "a", "b", "b"]}
        |> Plot.new(%{x: :x, y: :y, color: :g})
        |> Plot.theme(legend_position: :bottom)

      dots = fn options ->
        options = [medium: :spray, roughness: 0] ++ options
        svg = plot |> GigSketch.geom_sketch_line(options) |> svg()
        length(Regex.scan(~r/<circle [^>]*stroke: none; [^>]*fill-opacity: 0.20/, svg))
      end

      assert dots.([]) - dots.(show_legend: false) == 2 * 42
    end

    test "an annotated line, path or segment takes medium:" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      for {name, places} <- [
            line: [x: [1, 2], y: [1, 2]],
            path: [x: [2, 1], y: [1, 2]],
            segment: [x: 1, xend: 2, y: 1, yend: 2]
          ] do
        drawn = plot |> GigSketch.annotate_sketch(name, [medium: :brush, colour: "red"] ++ places)
        assert svg(drawn) =~ ~r/<polygon [^>]*stroke: none; fill: #FF0000/
      end
    end

    test "refuses a mark without what its delegate needs, or with a width that is no number" do
      assert_raise ArgumentError, ~r/geom_sketch_point\/3 needs :y/, fn ->
        @groups |> Plot.new(%{x: :x}) |> GigSketch.geom_sketch_point() |> Giggly.layer_data()
      end

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_col\/3 needs :y/, fn ->
        @groups |> Plot.new(%{x: :x}) |> GigSketch.geom_sketch_col() |> Giggly.layer_data()
      end

      assert_raise ArgumentError, ~r/maps :width to "g", a :string column/, fn ->
        @groups
        |> Plot.new(%{x: :x, y: :y, width: :g})
        |> GigSketch.geom_sketch_col()
        |> Giggly.layer_data()
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), each function's formals: a point half as
    # rough as the other marks.
    test "a point is half as rough as the other marks unless told otherwise" do
      roughness = fn module ->
        options = NimbleOptions.validate!([], module.options())
        module.new(options).sketch.roughness
      end

      assert Enum.map(
               [GigSketch.SketchBar, GigSketch.SketchLine, GigSketch.SketchPoint],
               roughness
             ) ==
               [1, 1, 0.5]
    end
  end

  describe "the drawing" do
    # At roughness 0 a bar is its outline, black, round hatching in its fill: the hatching under
    # the outline, the outline drawn twice.
    test "hatches each bar in its fill under its outline" do
      plot =
        %{"x" => ["a"], "y" => [3.0]}
        |> Plot.new(%{x: :x, y: :y})
        |> GigSketch.geom_sketch_col(roughness: 0)

      drawn = svg(plot)
      {hatching, _length} = :binary.match(drawn, "stroke: #A6A6A6")
      outlines = Regex.scan(~r/stroke-width: 1\.07; stroke: #000000/, drawn, return: :index)

      assert length(outlines) == 2
      assert Enum.all?(outlines, fn [{outline, _length}] -> hatching < outline end)
    end

    test "draws the same plot from the same seed, and another from another" do
      plot = Plot.new(@groups, %{x: :x, y: :y, fill: :g})

      assert svg(GigSketch.geom_sketch_col(plot, seed: 3)) ==
               svg(GigSketch.geom_sketch_col(plot, seed: 3))

      refute svg(GigSketch.geom_sketch_col(plot, seed: 3)) ==
               svg(GigSketch.geom_sketch_col(plot, seed: 4))
    end
  end

  describe "the legend" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the corner probes: a legend's keys stay
    # square whatever the bars' corner_radius.
    test "draws its keys square, however round the bars' corners" do
      options =
        NimbleOptions.validate!([corner_radius: 1, seed: 3], GigSketch.SketchBar.options())

      geom = GigSketch.SketchBar.new(options)

      key = %{
        fill: "#FF0000",
        color: "#000000",
        linewidth: 0.5,
        alpha: nil,
        linetype: {},
        roughness: 1
      }

      assert [%Giggly.Drawing.Styled{style: style}] = GigSketch.SketchBar.draw_key(geom, key, nil)
      assert style == %{geom.sketch | corner_radius: 0}
      assert geom.sketch.corner_radius == 1
    end

    test "draws its keys by hand, hatched as the bars are" do
      plot =
        %{"x" => ["a", "b"], "y" => [1.0, 2.0], "g" => ["p", "q"]}
        |> Plot.new(%{x: :x, y: :y, fill: :g})
        |> GigSketch.geom_sketch_col(roughness: 0)

      # A key drawn plainly would fill its rectangle with the colour; drawn by hand, it hatches in
      # it, as each bar does: the legend adds hatching in both groups' colours.
      hatching = fn plot, colour -> length(String.split(svg(plot), "stroke: " <> colour)) end
      unkeyed = Plot.theme(plot, legend_position: :none)

      for colour <- ["#F8766D", "#00BFC4"] do
        assert hatching.(plot, colour) > hatching.(unkeyed, colour)
      end
    end
  end

  describe "theme_sketch/2" do
    @plot Plot.new(%{"x" => [1.0, 2.0], "y" => [3.0, 4.0]}, %{x: :x, y: :y})

    test "given nothing, returns the theme at its defaults" do
      assert svg(Plot.theme(GigSketch.geom_sketch_point(@plot), GigSketch.theme_sketch())) ==
               svg(GigSketch.theme_sketch(GigSketch.geom_sketch_point(@plot)))
    end

    test "given its options alone, returns the theme a plot takes" do
      assert svg(Plot.theme(GigSketch.geom_sketch_point(@plot), GigSketch.theme_sketch(seed: 2))) ==
               svg(GigSketch.theme_sketch(GigSketch.geom_sketch_point(@plot), seed: 2))
    end

    test "draws its frame by hand only with rough_frame" do
      plain = @plot |> GigSketch.theme_sketch() |> Map.fetch!(:theme)

      rough =
        @plot |> GigSketch.theme_sketch(rough_frame: true, roughness: 2) |> Map.fetch!(:theme)

      styles = fn theme ->
        for {element, look} <- theme.settings,
            is_map(look),
            Map.has_key?(look, :style),
            into: %{},
            do: {element, Map.fetch!(look, :style)}
      end

      assert styles.(plain) == %{}

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), theme_sketch(rough_frame = TRUE,
      # roughness = 2): the ticks bow as much as they are rough, the frames and the strips 0.6 as
      # much; the major grid lines are 0.8 as rough as the ticks and bow as much, the minor plain.
      assert Map.new(styles.(rough), fn {element, style} ->
               {element, {style.roughness, style.bowing}}
             end) ==
               %{
                 axis_ticks: {2, 2},
                 legend_ticks: {2, 2},
                 panel_grid_major: {1.6, 2},
                 panel_border: {2, 1.2},
                 strip_background: {2, 1.2},
                 legend_frame: {2, 1.2}
               }
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), theme_sketch()'s elements at base_size 11:
    # its text in proportion to the base size, axis text 0.8 of it, the title 1.2, the subtitle 0.9
    # and the caption 0.7, the titles 8 pt above what follows and set left, the caption right; its
    # lines' widths in millimetres.
    test "sets ggsketch's sizes and line widths, its text in proportion to the base size" do
      theme = @plot |> GigSketch.theme_sketch(base_size: 10) |> Map.fetch!(:theme)
      below = %{left: {0, :pt}, right: {0, :pt}, bottom: {8, :pt}, top: {0, :pt}}

      assert measures(theme) == %{
               axis_title: %{size: 10},
               axis_text: %{size: 8.0},
               axis_ticks: %{linewidth: 0.4},
               panel_border: %{linewidth: 0.8},
               panel_grid_major: %{linewidth: 0.3},
               panel_grid_minor: %{linewidth: 0.2},
               plot_title: %{size: 12.0, margin: below, hjust: 0.0},
               plot_subtitle: %{size: 9.0, margin: below, hjust: 0.0},
               plot_caption: %{size: 7.0, hjust: 1.0}
             }
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), theme_sketch(rough_frame = TRUE): the frame
    # drawn by hand keeps the plain frame's widths, a colour bar's frame 0.6 mm and its ticks
    # 0.5 mm in the paper's colour, a strip grey90 in a grey40 outline of 0.6 mm; the frames bow
    # 0.6 as much as they are rough.
    test "draws its frame by hand in ggsketch's widths, from the seed given" do
      theme =
        @plot
        |> GigSketch.theme_sketch(rough_frame: true, roughness: 2, seed: 5)
        |> Map.fetch!(:theme)

      assert measures(theme, [
               :axis_ticks,
               :panel_grid_major,
               :panel_border,
               :strip_background,
               :legend_frame,
               :legend_ticks
             ]) == %{
               axis_ticks: %{linewidth: 0.4},
               panel_grid_major: %{linewidth: 0.3},
               panel_border: %{linewidth: 0.8},
               strip_background: %{linewidth: 0.6},
               legend_frame: %{linewidth: 0.6},
               legend_ticks: %{linewidth: 0.5}
             }

      assert theme.settings.legend_ticks.color == "#FFFEF5"
      assert theme.settings.panel_grid_major.color == "#D9D9D9"

      assert Map.take(theme.settings.strip_background, [:fill, :color]) ==
               %{fill: "#E5E5E5", color: "#666666"}

      assert theme.settings.panel_border.style.bowing == 1.2
      assert theme.settings.axis_ticks.style.bowing == 2

      assert for(
               {_element, %{style: style}} <- theme.settings,
               uniq: true,
               do: style.seed
             ) == [5]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), look6/f.R: each strip is one rectangle of
    # grey90 under its strokes, never hatched. Two facets here, so two strips.
    test "fills each facet's strip whole, to its own edges" do
      plot =
        @plot
        |> Plot.facet_wrap(:x)
        |> GigSketch.theme_sketch(rough_frame: true)

      assert corner_counts(plot, "#E5E5E5") == [4, 4]
    end

    test "refuses an option it does not know" do
      assert_raise NimbleOptions.ValidationError, ~r/paper/, fn ->
        GigSketch.theme_sketch(paper: :grid)
      end
    end

    test "refuses a base size or a roughness below 0, naming the value" do
      for {option, value} <- [base_size: -1, roughness: -0.5, roughness: :lots] do
        named = ~r/#{inspect(option)} option: .*got: #{Regex.escape(inspect(value))}$/

        assert_raise NimbleOptions.ValidationError, named, fn ->
          GigSketch.theme_sketch([{option, value}])
        end
      end
    end
  end

  describe "element_sketch_line/1 and element_sketch_rect/1" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1): element_sketch_line()'s roughness and bowing
    # are 0.5 each, element_sketch_rect()'s 0.6 and 0.4, both in 2 passes.
    test "take ggsketch's hand unless given one, and set nothing else" do
      hands =
        for element <- [GigSketch.element_sketch_line(), GigSketch.element_sketch_rect()] do
          [style: style] = element
          {style.roughness, style.bowing, style.passes, style.seed}
        end

      assert hands == [{0.5, 0.5, 2, 1}, {0.6, 0.4, 2, 1}]
    end

    test "take the hand's options, and leave the look to the theme" do
      hand = [roughness: 2, bowing: 3, n_passes: 1, seed: 7]

      for {element, look} <- [
            {GigSketch.element_sketch_line([color: "red"] ++ hand), [color: "red"]},
            {GigSketch.element_sketch_rect([fill: "red"] ++ hand), [fill: "red"]}
          ] do
        {style, rest} = Keyword.pop!(element, :style)
        assert {style.roughness, style.bowing, style.passes, style.seed} == {2, 3, 1, 7}
        assert rest == look
      end
    end

    # The panel's x breaks are 5 and its y breaks 5, so a pass each draws 10 major lines; the default
    # theme's are white and 1.07 pixels wide, its minor ones 0.53.
    test "draw a line of any theme by hand in the theme's own look" do
      plot =
        %{x: [0, 4], y: [0, 4]}
        |> Plot.new(%{x: :x, y: :y})
        |> Plot.geom_blank()

      plain = majors(svg(plot))
      line = GigSketch.element_sketch_line(n_passes: 1)
      sketched = majors(svg(Plot.theme(plot, panel_grid_major: line)))

      assert Enum.map(plain, fn points -> length(points) end) == List.duplicate(2, 10)
      assert length(sketched) == 10
      assert Enum.all?(sketched, fn points -> length(points) > 2 end)
    end

    test "fill a rectangle whole, to its own edges" do
      background = GigSketch.element_sketch_rect(fill: "#123456", color: "black", roughness: 3)
      plot = @plot |> Plot.geom_blank() |> Plot.theme(panel_background: background)

      assert corner_counts(plot, "#123456") == [4]
    end

    test "leave a look the theme does not take to Giggly to refuse" do
      line = GigSketch.element_sketch_line(rouhgness: 2)

      assert_raise NimbleOptions.ValidationError, ~r/rouhgness/, fn ->
        Plot.theme(@plot, axis_ticks: line)
      end
    end

    test "refuse a hand below 0 and a style of their own, naming what was given" do
      for {name, element} <- [
            {"element_sketch_line/1", &GigSketch.element_sketch_line/1},
            {"element_sketch_rect/1", &GigSketch.element_sketch_rect/1}
          ] do
        assert_raise NimbleOptions.ValidationError, ~r/:bowing option: .*got: -1$/, fn ->
          element.(bowing: -1)
        end

        error = assert_raise ArgumentError, fn -> element.(style: :wavy) end
        assert error.message =~ name
        assert error.message =~ ":wavy"
      end
    end

    test "refuse options that are not a list, at the call" do
      for {name, element} <- [
            element_sketch_line: &GigSketch.element_sketch_line/1,
            element_sketch_rect: &GigSketch.element_sketch_rect/1
          ] do
        error = assert_raise FunctionClauseError, fn -> element.(%{color: "red"}) end
        assert {error.module, error.function} == {GigSketch, name}
      end
    end

    # The points of each white line 1.07 pixels wide in a drawing, the default theme's major grid.
    defp majors(svg) do
      ~r/<polyline points='([^']*)' style='([^']*)'/
      |> Regex.scan(svg, capture: :all_but_first)
      |> Enum.filter(fn [_points, style] ->
        style =~ "stroke-width: 1.07" and style =~ "stroke: #FFFFFF"
      end)
      |> Enum.map(fn [points, _style] -> String.split(points) end)
    end
  end
end

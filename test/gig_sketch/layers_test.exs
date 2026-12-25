defmodule GigSketch.LayersTest do
  use ExUnit.Case, async: true

  alias Giggly.{DataFrame, Plot}

  # The layers drawing through Giggly's other geoms: each sets its rows up as Giggly's own
  # function does, takes ggsketch's looks and sketch, and draws by hand.

  @looks [
    :color,
    :fill,
    :linewidth,
    :alpha,
    :linetype,
    :size,
    :stroke,
    :shape,
    :roughness,
    :pressure,
    :medium
  ]

  @points %{
    "x" => [1.0, 2.0, 2.5, 3.0, 4.0, 4.5, 5.0, 6.0],
    "y" => [2.0, 3.5, 3.0, 5.0, 4.0, 6.5, 6.0, 7.5],
    "g" => ["a", "a", "a", "a", "b", "b", "b", "b"],
    "h" => ["p", "q", "p", "q", "p", "q", "p", "q"]
  }

  @ranges %{"x" => ["a", "b"], "y" => [2.0, 3.0], "lo" => [1.0, 2.0], "hi" => [3.0, 5.0]}

  # A surface over a grid, z rising toward its middle.
  @surface (for across <- 1..6, up <- 1..6, reduce: %{"x" => [], "y" => [], "z" => []} do
              table ->
                height = -:math.pow(across - 3.5, 2) - :math.pow(up - 3.5, 2)

                %{
                  "x" => [across * 1.0 | table["x"]],
                  "y" => [up * 1.0 | table["y"]],
                  "z" => [height | table["z"]]
                }
            end)

  # A map's features, as Elixir's JSON module decodes GeoJSON's: a square with a square hole, a
  # line and a point, in longitude and latitude.
  @features %{
    "geometry" => [
      %{
        "type" => "Polygon",
        "coordinates" => [
          [[-120, 35], [-105, 35], [-105, 45], [-120, 45], [-120, 35]],
          [[-115, 38], [-110, 38], [-110, 42], [-115, 42], [-115, 38]]
        ]
      },
      %{"type" => "LineString", "coordinates" => [[-100, 36], [-95, 40], [-90, 37]]},
      %{"type" => "Point", "coordinates" => [-95, 44]}
    ],
    "name" => ["ring", "line", "point"]
  }

  # Every column but the looks, which are ggsketch's, not Giggly's, its roughness, pressure and medium
  # among them.
  defp rows(plot) do
    frame = Giggly.layer_data(plot)

    Map.new(DataFrame.names(frame) -- @looks, fn column ->
      {column, DataFrame.pull(frame, column)}
    end)
  end

  defp look(plot, aesthetic), do: plot |> Giggly.layer_data() |> DataFrame.pull(aesthetic) |> hd()

  # Each new layer: its function, Giggly's own, the plot and the options both take.
  defp layers do
    points = Plot.new(@points, %{x: :x, y: :y})
    groups = Plot.new(@points, %{x: :g, y: :y})
    along = Plot.new(@points, %{x: :x})
    filled_along = Plot.new(@points, %{x: :x, fill: :h})
    filled_groups = Plot.new(@points, %{x: :g, y: :y, fill: :h})
    ranges = Plot.new(@ranges, %{x: :x, y: :y, ymin: :lo, ymax: :hi})
    surface = Plot.new(@surface, %{x: :x, y: :y, z: :z})
    sample = Plot.new(@points, %{sample: :y})
    square = fn x -> x * x end

    [
      {:area, points, []},
      {:ribbon, Plot.new(@points, %{x: :x, ymin: :x, ymax: :y}), []},
      {:density, along, []},
      {:histogram, along, [bins: 4]},
      {:histogram, filled_along, [bins: 4, position: :identity]},
      {:freqpoly, along, [bins: 4]},
      {:step, points, [direction: :vh]},
      {:segment, Plot.new(@points, %{x: :x, y: :y, xend: :y, yend: :x}), []},
      {:curve, Plot.new(@ranges, %{x: :lo, y: :y, xend: :hi, yend: :lo}), [curvature: -0.3]},
      {:spoke, points, [angle: 0.5, radius: 1]},
      {:rug, points, [sides: [:top, :right, :bottom, :left]]},
      {:smooth, points, [method: :lm]},
      {:quantile, points, []},
      {:qq, sample, []},
      {:qq_line, sample, []},
      {:function, Plot.new(), [fun: square, xlim: {0, 2}, n: 5]},
      {:boxplot, groups, []},
      {:boxplot, filled_groups, [position: {:dodge2, padding: 0.5}]},
      {:crossbar, ranges, [width: 0.9]},
      {:errorbar, ranges, [width: 0.9]},
      {:linerange, ranges, []},
      {:pointrange, ranges, []},
      {:violin, groups, []},
      {:violin, filled_groups, [position: :identity]},
      {:dotplot, along, [binwidth: 1]},
      {:dotplot, groups, [binaxis: :y, binwidth: 1, stackdir: :center]},
      {:tile, points, []},
      {:bin_2d, points, [bins: 3]},
      {:hex, points, [bins: 3]},
      {:contour, surface, []},
      {:contour_filled, surface, []},
      {:density_2d, points, []},
      {:density_2d_filled, points, []},
      {:sf, Plot.new(@features), []},
      {:count, points, []},
      {:jitter, points, [width: 0.2, height: 0.1]},
      {:abline, points, [intercept: [1, 2], slope: 0.5]},
      {:abline, points, [intercept: [1, 2], slope: [0.5, 1]]},
      {:hline, points, [yintercept: [3, 5]]},
      {:vline, points, [xintercept: 2]}
    ]
  end

  defp sketched(name, plot, options),
    do: apply(GigSketch, :"geom_sketch_#{name}", [plot, options])

  defp giggly(name, plot, options), do: apply(Plot, :"geom_#{name}", [plot, options])

  defp drawn(plot) do
    plot
    |> Giggly.to_svg()
    |> IO.iodata_to_binary()
  end

  # How many shapes a drawing holds, its text aside.
  defp shapes(svg), do: length(Regex.scan(~r/<(?!svg|g|text|tspan)[a-z]/, svg))

  describe "the layers' rows" do
    # But a dot plot's `width` binned along x, which nothing reads there, its boxes being its bins:
    # `geom_dotplot/3` sets 0.9 on every row, as R's `geom_dotplot()` hands `width` to its rows,
    # where through `Giggly.Plot.layer/3` it stays the stat's, the bin width.
    test "each sets its rows up as Giggly's own function does, given the same options" do
      for {name, plot, options} <- layers() do
        unread = if name == :dotplot and options[:binaxis] != :y, do: [:width], else: []

        assert {name, Map.drop(rows(sketched(name, plot, options)), unread)} ==
                 {name, Map.drop(rows(giggly(name, plot, options)), unread)}
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the functions' formals: `width = 0.5`.
    test "a crossbar and an error bar are half a unit wide unless told otherwise" do
      plot = Plot.new(@ranges, %{x: :x, y: :y, ymin: :lo, ymax: :hi})

      for name <- [:crossbar, :errorbar] do
        frame = name |> sketched(plot, []) |> Giggly.layer_data()

        assert {name, DataFrame.pull(frame, :xmin), DataFrame.pull(frame, :xmax)} ==
                 {name, [0.75, 1.75], [1.25, 2.25]}
      end
    end

    test "a reference line takes its places from a mapping, never the plot's" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      for {name, mapping} <- [
            hline: %{yintercept: :y},
            vline: %{xintercept: :x},
            abline: %{intercept: :x, slope: :y}
          ] do
        assert {name, rows(sketched(name, plot, mapping))} ==
                 {name, rows(giggly(name, plot, mapping))}
      end
    end

    test "a reference line takes the plot's mapping, or a place of nil, as Giggly's own does" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      assert rows(GigSketch.geom_sketch_hline(plot, %{yintercept: :y}, inherit_aes: true)) ==
               rows(Plot.geom_hline(plot, %{yintercept: :y}, inherit_aes: true))

      # Giggly's line of no place is an annotation's row, kept and drawn as nothing; a plugin's
      # layer drops the row, so neither draws a line.
      assert rows(GigSketch.geom_sketch_hline(plot, yintercept: nil)).yintercept == []
    end

    test "a sloped line given nothing runs through 0 at a slope of 1" do
      plot = Plot.new(@points, %{x: :x, y: :y})
      assert rows(GigSketch.geom_sketch_abline(plot)) == rows(Plot.geom_abline(plot))

      assert GigSketch.geom_sketch_abline(plot) |> Giggly.layer_data() |> DataFrame.pull(:slope) ==
               [1.0]
    end

    test "a reference line holds the places it is given as Giggly's own does" do
      plot = Plot.new(@points, %{x: :x, y: :y})
      level = plot |> GigSketch.geom_sketch_hline(yintercept: [3, 5]) |> Giggly.layer_data()
      sloped = plot |> GigSketch.geom_sketch_abline(intercept: 1, slope: 2) |> Giggly.layer_data()

      assert DataFrame.pull(level, :yintercept) === [3.0, 5.0]

      assert {DataFrame.pull(sloped, :intercept), DataFrame.pull(sloped, :slope)} ===
               {[1.0], [2.0]}

      dates =
        Plot.new(%{"d" => [~D[2020-01-01], ~D[2020-01-05]], "y" => [1.0, 2.0]}, %{x: :d, y: :y})

      assert rows(GigSketch.geom_sketch_vline(dates, xintercept: ~D[2020-01-03])) ==
               rows(Plot.geom_vline(dates, xintercept: ~D[2020-01-03]))
    end

    test "jittered points move as geom_jitter/3 moves them, by default or by a position" do
      plot = Plot.new(@points, %{x: :x, y: :y})
      assert rows(GigSketch.geom_sketch_jitter(plot)) == rows(Plot.geom_jitter(plot))

      assert rows(GigSketch.geom_sketch_jitter(plot, position: :identity)) ==
               rows(Plot.geom_point(plot))
    end
  end

  describe "the layers' refusals" do
    test "each names itself in its refusals, given the plot alone" do
      bare = Plot.new(@points)

      for {name, _plot, _options} <- layers(), name not in [:function, :abline, :sf] do
        assert_raise ArgumentError,
                     ~r/^GigSketch.geom_sketch_#{name}\/3 (runs along y, so it )?needs /,
                     fn ->
                       GigSketch |> apply(:"geom_sketch_#{name}", [bare]) |> Giggly.layer_data()
                     end
      end

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_abline\/3 needs :slope/, fn ->
        bare |> GigSketch.geom_sketch_abline(%{intercept: :x}) |> Giggly.layer_data()
      end

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_function\/3 cannot use :x/, fn ->
        GigSketch.geom_sketch_function(bare, %{x: :x}, fun: fn across -> across end)
      end
    end

    # An area's marks have no width of their own, so its layer takes none, as `geom_area/3` takes
    # none.
    test "a mark with no width of its own takes no width:" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      assert_raise NimbleOptions.ValidationError, ~r/unknown options \[:width\]/, fn ->
        GigSketch.geom_sketch_area(plot, width: 0.5)
      end
    end

    test "a reference line refuses places given both by options and by a mapping" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      assert_raise ArgumentError,
                   ~r/^GigSketch.geom_sketch_hline\/3 draws the lines yintercept: /,
                   fn ->
                     GigSketch.geom_sketch_hline(plot, %{yintercept: :y}, yintercept: 3)
                   end

      assert_raise ArgumentError, ~r/got: %\{intercept: :x\}$/, fn ->
        GigSketch.geom_sketch_abline(plot, %{intercept: :x}, slope: 2)
      end
    end

    test "a reference line given its places takes nothing from the plot's mapping" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      for {places, call} <- [
            {"hline/3 draws the lines yintercept:",
             fn -> GigSketch.geom_sketch_hline(plot, yintercept: 3, inherit_aes: true) end},
            {"abline/3 draws the lines intercept: and slope:",
             fn -> GigSketch.geom_sketch_abline(plot, inherit_aes: true) end}
          ] do
        assert_raise ArgumentError,
                     ~r/^GigSketch.geom_sketch_#{places} gives, so it takes nothing from the plot's mapping; leave out inherit_aes: true$/,
                     call
      end

      assert_raise ArgumentError,
                   ~r/^GigSketch.geom_sketch_hline\/3 draws the lines yintercept: /,
                   fn ->
                     GigSketch.geom_sketch_hline(plot, %{yintercept: :y}, yintercept: nil)
                   end
    end

    test "a frequency polygon pads its bins, so it takes no pad:" do
      plot = Plot.new(@points, %{x: :x})

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_freqpoly\/3 pads its bins/, fn ->
        GigSketch.geom_sketch_freqpoly(plot, pad: false)
      end
    end

    test "a sloped line refuses places that disagree on how many lines there are" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      assert_raise ArgumentError, ~r/:intercept 2 values and :slope 3 values/, fn ->
        GigSketch.geom_sketch_abline(plot, intercept: [1, 2], slope: [1, 2, 3])
      end
    end

    test "a level line needs its place from a mapping or its option" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_hline\/3 needs :yintercept/, fn ->
        plot |> GigSketch.geom_sketch_hline() |> Giggly.layer_data()
      end
    end

    test "jittered points take a position or how far they move, not both" do
      plot = Plot.new(@points, %{x: :x, y: :y})

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_jitter\/3 takes position: or/, fn ->
        GigSketch.geom_sketch_jitter(plot, width: 0.3, position: :identity)
      end
    end
  end

  describe "a map's features" do
    # Golden: ggplot2 4.0.3's `geom_sf()` ends `c(layer_sf(...), coord_sf(default = TRUE))`.
    test "are drawn as a map unless a coordinate system is chosen, before or after" do
      map = @features |> Plot.new() |> GigSketch.geom_sketch_sf()
      assert map.coord == Plot.geom_sf(Plot.new(@features)).coord

      for plot <- [
            @features |> Plot.new() |> Plot.coord_cartesian() |> GigSketch.geom_sketch_sf(),
            @features |> Plot.new() |> GigSketch.geom_sketch_sf() |> Plot.coord_cartesian()
          ] do
        assert plot.coord == Plot.coord_cartesian(Plot.new()).coord
      end
    end

    # Golden: ggsketch 2.0.0, `geom_sketch_sf()`'s formals: `inherit.aes = FALSE`.
    test "take nothing from the plot's mapping unless told to" do
      plot = Plot.new(@features, %{fill: :name})
      fills = fn layer -> layer |> Giggly.layer_data() |> DataFrame.pull(:fill) |> Enum.uniq() end

      assert fills.(GigSketch.geom_sketch_sf(plot)) == ["#A6A6A6"]
      assert length(fills.(GigSketch.geom_sketch_sf(plot, inherit_aes: true))) == 3
    end
  end

  describe "the layers' looks and sketch" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), each geom's default_aes.
    test "each takes ggsketch's colours where they are its own" do
      points = Plot.new(@points, %{x: :x, y: :y})
      groups = Plot.new(@points, %{x: :g, y: :y})
      ranges = Plot.new(@ranges, %{x: :x, y: :y, ymin: :lo, ymax: :hi})

      for {layer, color, fill} <- [
            {GigSketch.geom_sketch_area(points), :none, "#999999"},
            {GigSketch.geom_sketch_density(Plot.new(@points, %{x: :x})), :none, "#999999"},
            {GigSketch.geom_sketch_violin(groups), "#333333", "#B3B3B3"},
            {GigSketch.geom_sketch_boxplot(groups), "#333333", :none},
            {GigSketch.geom_sketch_crossbar(ranges), "#000000", :none},
            {GigSketch.geom_sketch_smooth(points, method: :lm), "#3366FF", "#999999"},
            {GigSketch.geom_sketch_tile(points), :none, "#A6A6A6"},
            {GigSketch.geom_sketch_dotplot(Plot.new(@points, %{x: :x})), "#000000", "#000000"}
          ] do
        assert {look(layer, :color), look(layer, :fill)} == {color, fill}
      end

      assert look(GigSketch.geom_sketch_dotplot(Plot.new(@points, %{x: :x})), :stroke) == 0.5

      # A hexagon's fill is its count's, through the fill scale; its outline is ggsketch's none.
      assert look(GigSketch.geom_sketch_hex(points, bins: 3), :color) == :none
      assert look(GigSketch.geom_sketch_smooth(points, method: :lm), :linewidth) == 1
      assert look(GigSketch.geom_sketch_smooth(points, method: :lm), :alpha) == 0.4

      assert look(
               GigSketch.geom_sketch_segment(
                 Plot.new(@points, %{x: :x, y: :y, xend: :x, yend: :y})
               ),
               :color
             ) ==
               "#000000"
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), each function's formals.
    test "each is as rough and bowed as ggsketch's, and fills as it does" do
      default = fn module, option ->
        module.options() |> Keyword.fetch!(option) |> Keyword.fetch!(:default)
      end

      for {module, roughness, bowing, fill_style} <- [
            {GigSketch.SketchAbline, 0.6, 0.5, :none},
            {GigSketch.SketchHline, 0.6, 0.5, :none},
            {GigSketch.SketchQuantile, 0.7, 0.5, :none},
            {GigSketch.SketchQqLine, 0.6, 0.5, :none},
            {GigSketch.SketchErrorbar, 0.7, 1, :none},
            {GigSketch.SketchPointrange, 0.7, 1, :none},
            {GigSketch.SketchContour, 0.7, 0.5, :none},
            {GigSketch.SketchArea, 1, 1, :hachure},
            {GigSketch.SketchViolin, 1, 1, :hachure},
            {GigSketch.SketchBoxplot, 0.8, 1, :solid},
            {GigSketch.SketchCrossbar, 0.7, 1, :solid},
            {GigSketch.SketchContourFilled, 0.7, 0.5, :solid},
            {GigSketch.SketchCurve, 1, 1, :none},
            {GigSketch.SketchSf, 1, 1, :hachure}
          ] do
        fill =
          if Keyword.has_key?(module.options(), :fill_style),
            do: default.(module, :fill_style),
            else: :none

        assert {module, default.(module, :roughness), default.(module, :bowing), fill} ==
                 {module, roughness, bowing, fill_style}
      end

      # A dot is a loop, as a point is, which does not bow.
      assert default.(GigSketch.SketchDotplot, :roughness) == 0.6
      refute Keyword.has_key?(GigSketch.SketchDotplot.options(), :bowing)
    end
  end

  describe "the drawing" do
    # A hand draws each of a layer's shapes as one or more, so never fewer in all.
    test "each draws its marks by hand, unlike Giggly's own layer, and leaves none out" do
      for {name, plot, options} <- layers() do
        hand = drawn(sketched(name, plot, options))
        own = drawn(giggly(name, plot, options))
        assert {name, hand != own} == {name, true}
        assert {name, shapes(hand) >= shapes(own)} == {name, true}
      end
    end
  end
end

defmodule GigSketch.OvalTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot

  # The circles' and ellipses' layers, geom_sketch_circle/3 and geom_sketch_ellipse/3, drawn by
  # gig_sketch's own geom, `GigSketch.SketchOval`.

  # A position needing every column a circle's or an ellipse's setup writes, moving nothing.
  defmodule Extents do
    use Giggly.Position

    defstruct []

    @impl Giggly.Position
    def required_aesthetics(_extents),
      do: Enum.map([:a, :b, :xmin, :xmax, :ymin, :ymax], fn name -> {name, "it reads it"} end)

    @impl Giggly.Position
    def compute_layer(_extents, frame, _axis_types), do: frame
  end

  @circles %{"x" => [2, 5, 8], "y" => [3, 4, 2], "r" => [1, 0.5, 1.5]}
  @ellipses %{"x" => [1, 4], "y" => [1, 3], "a" => [1.5, 0.5], "b" => [0.5, 1]}

  defp circles(options \\ []),
    do: @circles |> Plot.new(%{x: :x, y: :y, r: :r}) |> GigSketch.geom_sketch_circle(options)

  defp ellipses(options \\ [], rows \\ @ellipses),
    do: rows |> Plot.new(%{x: :x, y: :y, a: :a, b: :b}) |> GigSketch.geom_sketch_ellipse(options)

  defp column(plot, name), do: plot |> Giggly.layer_data() |> DataFrame.pull(name)

  # A plot drawn at ggsketch's probes' size, 10 in by 8 in.
  defp svg(plot) do
    plot
    |> Giggly.to_svg(width: 960, height: 768)
    |> IO.iodata_to_binary()
  end

  # Each polyline of twenty points or more, a loop rather than a hatch line or a legend key's
  # outline, as its points.
  defp loops(svg) do
    ~r/<polyline points='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [points] ->
      points
      |> String.split()
      |> Enum.map(fn pair ->
        [x, y] = String.split(pair, ",")
        {String.to_float(x), String.to_float(y)}
      end)
    end)
    |> Enum.filter(fn points -> length(points) >= 20 end)
  end

  describe "the layers' rows" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), golden.R's layer_data(): a circle's radii
    # are its r, and each row's extent its middle less and more them.
    test "a circle's radii are its r, its extent its middle less and more them" do
      plot = circles()

      assert column(plot, :a) == [1.0, 0.5, 1.5]
      assert column(plot, :b) == [1.0, 0.5, 1.5]
      assert column(plot, :xmin) == [1.0, 4.5, 6.5]
      assert column(plot, :xmax) == [3.0, 5.5, 9.5]
      assert column(plot, :ymin) == [2.0, 3.5, 0.5]
      assert column(plot, :ymax) == [4.0, 4.5, 3.5]
    end

    test "an ellipse's extent is its middle less and more a along x and b along y" do
      plot = ellipses()

      assert column(plot, :xmin) == [-0.5, 3.5]
      assert column(plot, :xmax) == [2.5, 4.5]
      assert column(plot, :ymin) == [0.5, 2.0]
      assert column(plot, :ymax) == [1.5, 4.0]
    end

    # A position runs after the geom's setup, as ggplot2's does, so it finds the radii and extent.
    test "a position finds the radii and extent its setup writes" do
      for {layer, positioned} <- [
            {circles(), circles(position: Extents)},
            {ellipses(), ellipses(position: Extents)}
          ] do
        assert Giggly.layer_data(positioned) == Giggly.layer_data(layer)
      end
    end

    test "a row missing its middle or a radius has no extent" do
      plot =
        %{"x" => [1, 2, 3], "y" => [1, 2, nil], "r" => [1, nil, 1]}
        |> Plot.new(%{x: :x, y: :y, r: :r})
        |> GigSketch.geom_sketch_circle()

      assert column(plot, :xmin) == [0, nil, 2]
      assert column(plot, :ymax) == [2, nil, nil]
    end

    test "each refuses a row without its radii, or with a radius that is no number" do
      plot = Plot.new(@circles, %{x: :x, y: :y})

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_circle\/3 needs :r/, fn ->
        plot |> GigSketch.geom_sketch_circle() |> Giggly.layer_data()
      end

      assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_ellipse\/3 needs :a, :b/, fn ->
        plot |> GigSketch.geom_sketch_ellipse() |> Giggly.layer_data()
      end

      assert_raise ArgumentError, ~r/maps :r to "name", a :string column/, fn ->
        %{"x" => [1], "y" => [1], "name" => ["p"]}
        |> Plot.new(%{x: :x, y: :y, r: :name})
        |> GigSketch.geom_sketch_circle()
        |> Giggly.layer_data()
      end

      for radius <- [:a, :b] do
        assert_raise ArgumentError, ~r/maps :#{radius} to "name", a :string column/, fn ->
          %{"x" => [1], "y" => [1], "a" => [1], "b" => [1], "name" => ["p"]}
          |> Plot.new(Map.merge(%{x: :x, y: :y, a: :a, b: :b}, %{radius => :name}))
          |> GigSketch.geom_sketch_ellipse()
          |> Giggly.layer_data()
        end
      end
    end
  end

  describe "the drawing" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), golden.R at roughness 0 and one pass: each
    # loop's vertices lie on the ellipse fitted to ggsketch's, as many as ggsketch draws, a circle
    # on axes of different scales drawn as an ellipse, each radius in its axis's units, a negative
    # radius drawn as its size, as ggsketch draws it.
    test "draws each loop on ggsketch's ellipse, with as many vertices" do
      negative = %{@ellipses | "a" => [-1.5, -0.5], "b" => [-0.5, 1]}

      golden_ellipses = [
        {{246.37, 450.501}, {187.261, 70.081}, 63},
        {{620.89, 170.174}, {62.42, 140.164}, 49}
      ]

      for {plot, ellipses} <- [
            {circles(roughness: 0, n_passes: 1),
             [
               {{132.545, 213.974}, {73.436, 122.645}, 46},
               {{352.851, 91.329}, {36.719, 61.322}, 24},
               {{573.158, 336.619}, {110.153, 183.966}, 68}
             ]},
            {ellipses(roughness: 0, n_passes: 1), golden_ellipses},
            {ellipses([roughness: 0, n_passes: 1], negative), golden_ellipses}
          ] do
        loops = loops(svg(plot))
        assert length(loops) == length(ellipses)

        Enum.zip_with(loops, ellipses, fn loop, {{centre_x, centre_y}, {across, up}, count} ->
          assert length(loop) == count

          assert Enum.all?(loop, fn {x, y} ->
                   abs(((x - centre_x) / across) ** 2 + ((y - centre_y) / up) ** 2 - 1) < 0.002
                 end)
        end)
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R: a row with a radius of 0 draws
    # nothing, and each other its passes' loops.
    test "draws a loop for each pass of each row with no radius of 0, however small" do
      rows = %{
        "x" => [1, 3, 5, 7, 9],
        "y" => [1, 1, 1, 1, 1],
        "a" => [1, 0, 1, 0.001, 1],
        "b" => [1, 1, 0, 1, 0.001]
      }

      assert length(loops(svg(ellipses([], rows)))) == 6
      assert length(loops(svg(ellipses([n_passes: 3], rows)))) == 9
    end

    test "draws a row missing its middle or a radius as nothing" do
      drawn =
        %{"x" => [1, 2, 3], "y" => [1, 2, nil], "r" => [1, nil, 1]}
        |> Plot.new(%{x: :x, y: :y, r: :r})
        |> GigSketch.geom_sketch_circle()
        |> svg()

      assert length(loops(drawn)) == 2
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe2.R and golden.R: a layer's outlines
    # are its first row's width and line type, black and unfilled unless told, the alpha the
    # outline's and the fill's both.
    test "draws every outline in the first row's width and line type, the alpha on both" do
      drawn =
        Plot.new()
        |> GigSketch.annotate_sketch(:circle,
          x: [1, 3],
          y: 1,
          r: 0.5,
          linewidth: [2, 0.5],
          linetype: [:dashed, :solid],
          colour: "blue",
          fill: "red",
          alpha: 0.5,
          roughness: 0
        )
        |> svg()

      outlines = Regex.scan(~r/style='stroke-width: 4\.27; stroke: #0000FF;[^']*'/, drawn)
      assert length(outlines) == 4
      assert Enum.all?(outlines, fn [style] -> style =~ "stroke-dasharray" end)
      assert Enum.all?(outlines, fn [style] -> style =~ "stroke-opacity: 0.50" end)

      hachure = Regex.scan(~r/style='[^']*stroke: #FF0000;[^']*'/, drawn)
      assert hachure != []
      assert Enum.all?(hachure, fn [style] -> style =~ "stroke-opacity: 0.50" end)

      assert {column(circles(), :color), column(circles(), :fill), column(circles(), :linewidth)} ==
               {List.duplicate("#000000", 3), List.duplicate(nil, 3), List.duplicate(0.5, 3)}
    end

    # Golden: ggsketch 2.0.0, probe2.R: a layer whose first row's width is missing draws no outline.
    test "draws no outline in a blank line, or where the first row's width is missing" do
      drawn = svg(circles(linetype: :blank, fill: "red", fill_style: :solid))

      assert loops(drawn) == []
      assert drawn =~ "fill: #FF0000"

      unwidthed =
        @circles
        |> Map.put("width", [nil, 1, 2])
        |> Plot.new(%{x: :x, y: :y, r: :r, linewidth: :width})
        |> GigSketch.geom_sketch_circle()

      assert loops(svg(unwidthed)) == []
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the spread in points of each outline at a
    # roughness of 0 on a page 20 in square, coord_radial() and theme_void(). There a radius's end
    # is off its middle both ways, and ggsketch takes the distance along the radius's own axis. An
    # outline's points are spaced by its seed, so its spread is right only to within a few tenths.
    test "under radial coordinates measures each radius along its own axis" do
      rows = %{"x" => [1, 2, 4], "y" => [1, 3, 2], "a" => [0.5, 0.3, 0.6], "b" => [0.6, 0.5, 0.4]}

      drawn =
        [roughness: 0, n_passes: 1, fill: :none]
        |> ellipses(rows)
        |> Plot.coord_radial()
        |> Plot.theme_void()
        |> Giggly.to_svg(width: 1920, height: 1920)
        |> IO.iodata_to_binary()
        |> loops()

      golden = [{41.1108, 112.765}, {328.668, 122.13}, {368.295, 58.8942}]
      assert length(drawn) == length(golden)

      Enum.zip_with(drawn, golden, fn points, {width, height} ->
        {left, right} = points |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
        {top, bottom} = points |> Enum.map(fn {_x, y} -> y end) |> Enum.min_max()
        assert_in_delta right - left, width, 2
        assert_in_delta bottom - top, height, 2
      end)
    end
  end

  describe "the layers' options" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the functions' formals.
    test "each takes the hand's options but bowing:, and the fill's, hatched by default" do
      for module <- [GigSketch.SketchCircle, GigSketch.SketchEllipse] do
        options = module.options()
        refute Keyword.has_key?(options, :bowing)
        assert options[:fill_style][:default] == :hachure
      end

      assert_raise NimbleOptions.ValidationError, ~r/bowing/, fn -> circles(bowing: 2) end
    end

    # Its fill's lines are drawn unbowed, as ggsketch's are; its key's outline bows, as every
    # sketched key's does.
    test "draws its fill unbowed and its key bowed" do
      options = NimbleOptions.validate!([seed: 3], GigSketch.SketchCircle.options())
      geom = GigSketch.SketchCircle.new(options)

      key = %{
        fill: "#FF0000",
        color: "#000000",
        linewidth: 0.5,
        alpha: nil,
        linetype: {},
        roughness: 1
      }

      assert geom.sketch.bowing == 0

      assert [%Giggly.Drawing.Styled{style: style}] =
               GigSketch.SketchCircle.draw_key(geom, key, nil)

      assert style == %{geom.sketch | bowing: 1}
    end
  end
end

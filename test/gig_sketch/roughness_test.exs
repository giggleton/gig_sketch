defmodule GigSketch.RoughnessTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot

  # `roughness` mapped from the data (`GigSketch.Roughness`): the layers that take it, its scale,
  # and each mark and legend key drawn as rough as its value.

  @rows %{
    "x" => [1.0, 2.0, 3.0],
    "y" => [5.0, 5.0, 5.0],
    "right" => [1.5, 2.5, 3.5],
    "top" => [6.0, 6.0, 6.0],
    "name" => ["a", "b", "c"],
    "day" => [~D[2026-01-01], ~D[2026-01-02], ~D[2026-01-03]],
    "doubt" => [1.0, 3.0, 5.0],
    "gap" => [1.0, nil, 5.0],
    "even" => [2.0, 2.0, 2.0],
    "straight" => [0.0, 8.0, 0.0],
    "below" => [0.0, -1.0, 1.0]
  }

  # Every layer that takes a mapped roughness: its function, its mapping, and its own options; but
  # geom_sketch_count/3, whose count keeps no column of the table's (see "the scale").
  @layers [
    {:geom_sketch_col, %{x: :x, y: :y}, []},
    {:geom_sketch_bar, %{x: :x}, []},
    {:geom_sketch_histogram, %{x: :x}, [binwidth: 1]},
    {:geom_sketch_rect, %{xmin: :x, xmax: :right, ymin: :y, ymax: :top}, []},
    {:geom_sketch_tile, %{x: :x, y: :y}, [colour: "black"]},
    {:geom_sketch_bin_2d, %{x: :x, y: :y}, [bins: 3, colour: "black"]},
    {:geom_sketch_point, %{x: :x, y: :y}, []},
    {:geom_sketch_jitter, %{x: :x, y: :y}, []},
    {:geom_sketch_qq, %{sample: :y}, []},
    {:geom_sketch_segment, %{x: :x, y: :y, xend: :right, yend: :top}, []},
    {:geom_sketch_spoke, %{x: :x, y: :y, angle: :x}, [radius: 1]},
    {:geom_sketch_circle, %{x: :x, y: :y, r: {:constant, 0.4}}, []},
    {:geom_sketch_ellipse, %{x: :x, y: :y, a: {:constant, 0.4}, b: {:constant, 0.2}}, []}
  ]

  defp sketched(function, mapping, options),
    do: apply(GigSketch, function, [Plot.new(@rows), mapping, options])

  defp bars(mapping \\ %{}, options \\ []) do
    @rows
    |> Plot.new(%{x: :x, y: :y})
    |> GigSketch.geom_sketch_col(mapping, options)
  end

  defp roughnesses(plot) do
    plot
    |> Giggly.layer_data()
    |> DataFrame.pull(:roughness)
  end

  defp assert_roughnesses(plot, golden) do
    drawn = roughnesses(plot)
    assert length(drawn) == length(golden)

    Enum.zip_with(drawn, golden, fn roughness, expected ->
      assert_in_delta roughness, expected, 1.0e-12
    end)
  end

  defp svg(plot) do
    plot
    |> Giggly.to_svg()
    |> IO.iodata_to_binary()
  end

  defp unkeyed(plot) do
    plot
    |> Plot.theme(legend_position: :none)
    |> svg()
  end

  # The box round each black stroke, an outline or a line: its left, right, top and bottom.
  defp strokes(plot) do
    ~r/<polyline points='([^']*)' style='[^']*stroke: #000000/
    |> Regex.scan(svg(plot), capture: :all_but_first)
    |> Enum.map(fn [points] ->
      places =
        points
        |> String.split([" ", ","], trim: true)
        |> Enum.map(&String.to_float/1)
        |> Enum.chunk_every(2)

      {left, right} = places |> Enum.map(fn [x, _y] -> x end) |> Enum.min_max()
      {top, bottom} = places |> Enum.map(fn [_x, y] -> y end) |> Enum.min_max()
      [left, right, top, bottom]
    end)
  end

  # Whether two strokes reach as far each way, within half a point.
  defp alike?(stroke, other) do
    stroke
    |> Enum.zip_with(other, fn edge, other_edge -> abs(edge - other_edge) end)
    |> Enum.all?(fn apart -> apart < 0.5 end)
  end

  defp built(module, options),
    do: module.new(NimbleOptions.validate!(options, module.options()))

  describe "the layers" do
    # A mapped 2 in every row draws as the layer's own 2 does, whichever layer: the mapping reaches
    # its marks, its legend aside, whose keys for another aesthetic are as rough as the layer's own
    # default. ggsketch's histogram, bin and quantile layers take the mapping and draw at their
    # own roughness whatever it says, which gig_sketch does not copy.
    test "each that takes a mapped roughness draws its marks as rough as it says" do
      for {function, mapping, options} <- @layers do
        mapped =
          function
          |> sketched(Map.merge(mapping, %{roughness: :even, group: {:constant, 1}}), options)
          |> Plot.scale_continuous_identity(:roughness)
          |> unkeyed()

        grouped = Map.put(mapping, :group, {:constant, 1})
        set = function |> sketched(grouped, [roughness: 2] ++ options) |> unkeyed()

        assert {function, mapped == set} == {function, true}
        refute mapped == function |> sketched(grouped, options) |> unkeyed()
      end
    end

    # At a roughness of 0 a stroke lies on its mark, whatever its seed, its points alone spaced
    # otherwise, so the first and last marks' strokes reach as far as those of a layer of roughness
    # 0, in the rows' order, and only the middle's stray.
    test "draw each mark at its own roughness, in the rows' order" do
      for {function, mapping, options} <- [
            {:geom_sketch_col, %{x: :x, y: :y}, []},
            {:geom_sketch_point, %{x: :x, y: :y}, [size: 10]},
            {:geom_sketch_segment, %{x: :x, y: :y, xend: :right, yend: :top}, []},
            {:geom_sketch_circle, %{x: :x, y: :y, r: {:constant, 0.4}}, []}
          ] do
        options = [n_passes: 1] ++ options

        straight = function |> sketched(mapping, [roughness: 0] ++ options) |> strokes()

        drawn =
          function
          |> sketched(Map.put(mapping, :roughness, :straight), options)
          |> Plot.scale_continuous_identity(:roughness)
          |> strokes()

        assert {function, Enum.zip_with(straight, drawn, &alike?/2)} ==
                 {function, [true, false, true]}
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), layer_data(): a layer mapping no roughness
    # holds its own in every row, 1 for a bar and 0.5 for a point.
    test "that map none hold their own in every row" do
      points = @rows |> Plot.new(%{x: :x, y: :y}) |> GigSketch.geom_sketch_point()

      assert roughnesses(bars()) == [1, 1, 1]
      assert roughnesses(points) == [0.5, 0.5, 0.5]
      assert roughnesses(bars(roughness: 3)) == [3, 3, 3]
      assert roughnesses(sketched(:geom_sketch_circle, %{x: :x, y: :y, r: :x}, [])) == [1, 1, 1]
    end

    # As in ggplot2 and ggsketch, a look set for a layer is every mark's, over a mapped one.
    test "given a roughness draw every mark so, whatever is mapped" do
      circle = %{x: :x, y: :y, r: {:constant, 0.4}}
      mapped = Map.put(circle, :roughness, :doubt)

      assert svg(bars(%{roughness: :doubt}, roughness: 0)) == svg(bars(roughness: 0))

      assert svg(sketched(:geom_sketch_circle, mapped, roughness: 0)) ==
               svg(sketched(:geom_sketch_circle, circle, roughness: 0))
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), layer_data(): text, which roughness has no
    # scale for, mapped by the layer or the plot under the layer's own, is dropped and splits
    # nothing, one group of no key.
    test "given a roughness drop the mapped one whatever it is, the plot's too" do
      plotwide = Plot.new(@rows, %{x: :x, y: :y, xend: :right, yend: :top, roughness: :name})
      segment = %{x: :x, y: :y, xend: :right, yend: :top, roughness: :name}

      for plot <- [
            sketched(:geom_sketch_segment, segment, roughness: 2),
            GigSketch.geom_sketch_segment(plotwide, roughness: 2)
          ] do
        assert roughnesses(plot) == [2, 2, 2]
        assert plot |> Giggly.layer_data() |> DataFrame.pull(:group) == [-1, -1, -1]
      end
    end

    # Golden: ggsketch 2.0.0, its layers' accepted aesthetics.
    test "of lines, hexagons and polygons take none: their own is refused, the plot's passed over" do
      plot = Plot.new(@rows, %{x: :x, y: :y, roughness: :doubt})
      plain = Plot.new(@rows, %{x: :x, y: :y})

      for function <- [:geom_sketch_line, :geom_sketch_hex, :geom_sketch_polygon] do
        error =
          assert_raise ArgumentError, fn ->
            apply(GigSketch, function, [plain, %{roughness: :doubt}, []])
          end

        assert Exception.message(error) =~ "roughness"
        assert svg(apply(GigSketch, function, [plot])) == svg(apply(GigSketch, function, [plain]))
      end
    end
  end

  describe "a mark's roughness" do
    test "missing or outside the scale's limits is refused, unless na_value: gives one" do
      limited = fn options ->
        %{roughness: :doubt}
        |> bars()
        |> GigSketch.scale_roughness_continuous([limits: {1, 4}] ++ options)
      end

      circles = sketched(:geom_sketch_circle, %{x: :x, y: :y, r: :x, roughness: :gap}, [])

      for plot <- [bars(%{roughness: :gap}), limited.([]), circles] do
        error = assert_raise ArgumentError, fn -> svg(plot) end
        assert Exception.message(error) =~ "nil"
        assert Exception.message(error) =~ "na_value:"
      end

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), limits = c(1, 4), na.value = 2.
      assert_roughnesses(limited.(na_value: 2), [0.01, 0.503333333333333, 2])
      assert svg(limited.(na_value: 2)) =~ "<polyline"
    end

    test "may be missing where the mark is missing its place, and is not drawn" do
      rows = %{"x" => [1.0, nil, 3.0], "y" => [1.0, 2.0, 3.0], "rough" => [0.0, nil, 0.0]}

      for {function, mapping} <- [
            {:geom_sketch_point, %{x: :x, y: :y}},
            {:geom_sketch_circle, %{x: :x, y: :y, r: {:constant, 0.4}}}
          ] do
        plot =
          rows
          |> Plot.new(Map.put(mapping, :roughness, :rough))
          |> then(fn plot -> apply(GigSketch, function, [plot, [n_passes: 1]]) end)
          |> Plot.scale_continuous_identity(:roughness)

        assert length(strokes(plot)) == 2
      end
    end

    test "below 0, or no number, is refused, naming it" do
      below =
        %{roughness: :below}
        |> bars()
        |> Plot.scale_continuous_identity(:roughness)

      text =
        %{roughness: :name}
        |> bars()
        |> Plot.scale_discrete_manual(:roughness, values: ["low", "low", "low"])

      for {plot, value} <- [{below, "-1.0"}, {text, ~s("low")}] do
        error = assert_raise ArgumentError, fn -> svg(plot) end
        assert Exception.message(error) =~ value
        refute Exception.message(error) =~ "na_value:"
      end
    end
  end

  describe "the scale" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), layer_data() of a mapped 1, 3 and 5, or of
    # three days, under each scale.
    test "runs from 0.01 to 0.75 unless given another range, and takes a scale's options" do
      scaled = fn options ->
        %{roughness: :doubt}
        |> bars()
        |> GigSketch.scale_roughness_continuous(options)
      end

      assert_roughnesses(bars(%{roughness: :doubt}), [0.01, 0.38, 0.75])
      assert_roughnesses(bars(%{roughness: :day}), [0.01, 0.38, 0.75])

      circles = sketched(:geom_sketch_circle, %{x: :x, y: :y, r: :x, roughness: :doubt}, [])
      assert_roughnesses(circles, [0.01, 0.38, 0.75])
      assert_roughnesses(scaled.([]), [0.01, 0.38, 0.75])
      assert_roughnesses(scaled.(range: {0, 3}), [0, 1.5, 3])
      assert_roughnesses(scaled.(limits: {0, 10}), [0.084, 0.232, 0.38])
      assert_roughnesses(scaled.(transform: :log10), [0.01, 0.515128583919629, 0.75])
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), scale_discrete_manual("roughness", ...).
    test "given by hand takes text, which has none of its own" do
      plot = bars(%{roughness: :name})
      error = assert_raise ArgumentError, fn -> Giggly.layer_data(plot) end
      assert Exception.message(error) =~ "roughness"

      by_hand = Plot.scale_discrete_manual(plot, :roughness, values: [0, 1, 3])
      assert roughnesses(by_hand) == [0, 1, 3]
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), geom_sketch_count() over a place counted twice
    # and two counted once: roughness mapped to after_stat(n), and to a column, which its count
    # leaves out. Its histogram draws at 1 whatever is mapped (see "the layers"); the bins here
    # count 1, 2 and 1.
    test "takes what a stat computes" do
      points =
        Plot.new(%{"x" => [1, 1, 2, 3], "y" => [1, 1, 2, 1], "q" => [1, 1, 5, 5]}, %{x: :x})

      counted = fn mapping -> GigSketch.geom_sketch_count(points, Map.put(mapping, :y, :y)) end

      assert_roughnesses(counted.(%{roughness: {:after_stat, [:n]}}), [0.75, 0.01, 0.01])
      assert_roughnesses(counted.(%{roughness: :q}), [0.5, 0.5, 0.5])

      bins =
        %{"x" => [1, 2, 2, 3]}
        |> Plot.new(%{x: :x})
        |> GigSketch.geom_sketch_histogram(%{roughness: {:after_stat, [:count]}}, binwidth: 1)

      assert_roughnesses(bins, [0.01, 0.75, 0.01])
    end

    test "refuses a range that is no pair of numbers, 0 or more" do
      for range <- [{-1, 2}, {0, -1}, {"a", 1}, {0, "b"}, [0, 1]] do
        error =
          assert_raise NimbleOptions.ValidationError, fn ->
            GigSketch.scale_roughness_continuous(bars(), range: range)
          end

        assert {error.key, error.value} == {:range, range}
        assert Exception.message(error) =~ inspect(range)
      end

      assert roughnesses(
               GigSketch.scale_roughness_continuous(bars(%{roughness: :doubt}), range: {2, 0})
             ) == [2.0, 1.0, 0.0]
    end

    test "refuses what is no plot, and options that are no list" do
      for arguments <- [[%{}, []], [bars(), %{range: {0, 1}}]] do
        error =
          assert_raise FunctionClauseError, fn ->
            apply(GigSketch, :scale_roughness_continuous, arguments)
          end

        assert {error.module, error.function} == {GigSketch, :scale_roughness_continuous}
      end
    end

    test "refuses a palette and an option it does not know, and names itself" do
      error =
        assert_raise ArgumentError, fn ->
          GigSketch.scale_roughness_continuous(bars(), palette: {:rescale, {0, 1}})
        end

      assert Exception.message(error) =~ "GigSketch.scale_roughness_continuous/2 "
      assert Exception.message(error) =~ "palette:"

      assert_raise NimbleOptions.ValidationError, ~r/rnage/, fn ->
        GigSketch.scale_roughness_continuous(bars(), rnage: {0, 1})
      end

      # A refusal of Giggly's names the function called.
      error =
        assert_raise ArgumentError, fn ->
          GigSketch.scale_roughness_continuous(bars(), labels: ["one"])
        end

      assert Exception.message(error) =~ "GigSketch.scale_roughness_continuous/2 "
    end
  end

  describe "the legend" do
    # Golden: ggsketch 2.0.0, scale_roughness_continuous()'s formals: guide = "none".
    test "is drawn only where the scale asks for it" do
      titled = fn plot -> svg(plot) =~ ">doubt</text>" end
      plot = bars(%{roughness: :doubt})

      refute titled.(plot)
      refute titled.(GigSketch.scale_roughness_continuous(plot))
      refute titled.(GigSketch.scale_roughness_continuous(plot, range: {0, 2}))
      assert titled.(GigSketch.scale_roughness_continuous(plot, guide: :legend))
    end

    # ggsketch draws a roughness legend's keys all alike, at the layer's own; here each shows its
    # value, unless the layer gives every mark one.
    test "draws each key as rough as its value" do
      key = %{
        fill: "#FF0000",
        color: "#000000",
        linewidth: 0.5,
        alpha: nil,
        linetype: {},
        roughness: 2.5
      }

      for module <- [GigSketch.SketchBar, GigSketch.SketchCircle] do
        assert [%{style: style}] = module.draw_key(built(module, []), key, nil)
        assert {module, style.roughness} == {module, 2.5}
      end
    end

    # Two keys after three bars, against those of a scale drawing every value at 0: the lowest
    # value's key as straight, the highest's not.
    test "of a plot draws each key as its break's value is drawn" do
      drawn = fn range ->
        %{roughness: :doubt}
        |> bars(n_passes: 1)
        |> GigSketch.scale_roughness_continuous(range: range, guide: :legend, breaks: [1, 5])
        |> strokes()
        |> Enum.drop(3)
      end

      assert Enum.zip_with(drawn.({0, 0}), drawn.({0, 8}), &alike?/2) == [true, false]
    end
  end

  test "the option's default is the geom's own, 1, or 0.5 for a point" do
    for {module, roughness} <- [
          {GigSketch.SketchBar, 1},
          {GigSketch.SketchSpoke, 1},
          {GigSketch.SketchEllipse, 1},
          {GigSketch.SketchPoint, 0.5}
        ] do
      assert {module, built(module, []).sketch.roughness} == {module, roughness}
    end
  end
end

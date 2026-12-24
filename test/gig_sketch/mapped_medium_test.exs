defmodule GigSketch.MappedMediumTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot

  # `medium` mapped from the data (`GigSketch.MappedMedium`): the layers that take it, its scale,
  # and each line and legend key drawn in its medium.

  # Three lines of three places, named by `who`.
  @rows %{
    "x" => [1.0, 2.0, 3.0, 1.0, 2.0, 3.0, 1.0, 2.0, 3.0],
    "y" => [1.0, 1.4, 1.2, 2.0, 2.5, 2.1, 3.0, 3.6, 3.3],
    "who" => ["p", "p", "p", "q", "q", "q", "r", "r", "r"],
    "first" => [true, true, true, false, false, false, false, false, false],
    "tool" => ["ink", "ink", "ink", "pen", "pen", "pen", "marker", "marker", "marker"],
    "gap" => ["p", "p", "p", nil, nil, nil, "r", "r", "r"],
    "one" => ["z", "z", "z", "z", "z", "z", "z", "z", "z"],
    "weight" => [1.0, 1.0, 1.0, 3.0, 3.0, 3.0, 5.0, 5.0, 5.0]
  }

  @ggsketch_order [
    :ink,
    :fountain_pen,
    :ballpoint,
    :brush,
    :pencil,
    :charcoal,
    :pastel,
    :chalk,
    :marker,
    :highlighter,
    :crayon,
    :spray
  ]

  # Every layer that takes a mapped medium: its function, its mapping, and its own options.
  @layers [
    {:geom_sketch_line, %{x: :x, y: :y}, []},
    {:geom_sketch_path, %{x: :x, y: :y}, []},
    {:geom_sketch_step, %{x: :x, y: :y}, []},
    {:geom_sketch_segment, %{x: :x, y: :y, xend: {:constant, 2}, yend: :y}, []},
    {:geom_sketch_spoke, %{x: :x, y: :y, angle: :y}, [radius: 1]},
    {:geom_sketch_freqpoly, %{x: :y}, [bins: 3]},
    {:geom_sketch_function, %{}, [fun: &Function.identity/1]},
    {:geom_sketch_contour, %{x: :x, y: :who, z: :y}, [bins: 3]},
    {:geom_sketch_density_2d, %{x: :x, y: :y}, []},
    {:geom_sketch_qq_line, %{sample: :y}, []},
    {:geom_sketch_quantile, %{x: :x, y: :y}, [quantiles: [0.5]]}
  ]

  defp sketched(function, mapping, options),
    do: apply(GigSketch, function, [Plot.new(@rows, %{x: :x}), mapping, options])

  defp lines(mapping, options \\ []) do
    @rows
    |> Plot.new(%{x: :x, y: :y})
    |> GigSketch.geom_sketch_line(mapping, options)
  end

  # Each group's medium, in the groups' order.
  defp media(plot) do
    frame = Giggly.layer_data(plot)

    [DataFrame.pull(frame, :group), DataFrame.pull(frame, :medium)]
    |> Enum.zip()
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.map(fn {_group, medium} -> medium end)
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

  # The opacity of each black ribbon, a filled shape, in the order drawn, 1 where none is written.
  defp ribbons(svg) do
    ~r/<polygon points='[^']*' style='([^']*fill: #000000[^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [style] ->
      case Regex.run(~r/fill-opacity: ([\d.]+)/, style) do
        [_all, opacity] -> String.to_float(opacity)
        nil -> 1.0
      end
    end)
  end

  # The pen's strokes, black lines.
  defp strokes(svg), do: length(Regex.scan(~r/<polyline[^>]*stroke: #000000/, svg))

  describe "the layers" do
    # The media's one value draws as the layer's own `medium:` does, whichever layer: the mapping
    # reaches its lines.
    test "each that takes medium: takes a mapped one, and draws its lines in it" do
      for {function, mapping, options} <- @layers do
        mapping = Map.put(mapping, :group, {:constant, 1})

        mapped =
          function
          |> sketched(Map.put(mapping, :medium, {:constant, "z"}), options)
          |> GigSketch.scale_medium_discrete(media: [:marker])
          |> unkeyed()

        set = function |> sketched(mapping, [medium: :marker] ++ options) |> unkeyed()

        assert {function, mapped == set} == {function, true}
        refute mapped == function |> sketched(mapping, options) |> unkeyed()
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), layer_data(): each group's medium.
    test "split their rows by it, a medium to each line in ggsketch's order" do
      for function <- [:geom_sketch_line, :geom_sketch_path, :geom_sketch_step] do
        plot = sketched(function, %{x: :x, y: :y, medium: :who}, [])
        assert {function, media(plot)} == {function, [:ink, :fountain_pen, :ballpoint]}
      end

      assert media(lines(%{medium: :first})) == [:ink, :fountain_pen]
    end

    # An ink's ribbon is opaque and a marker's two are a quarter so; the pen draws its two strokes.
    test "draw each line in its own medium, in the lines' order" do
      by_hand = fn values ->
        %{medium: :who}
        |> lines()
        |> Plot.scale_discrete_manual(:medium, values: values)
        |> unkeyed()
      end

      assert ribbons(by_hand.([:ink, :pen, :marker])) == [1.0, 0.25, 0.25]
      assert strokes(by_hand.([:ink, :pen, :marker])) == 2
      assert ribbons(by_hand.([:marker, :pen, :ink])) == [0.25, 0.25, 1.0]
    end

    # Rows out of their lines' order: a line's are its group's, wherever they stand.
    test "draw each line whole, however its rows are ordered" do
      mixed = Map.new(@rows, fn {name, values} -> {name, shuffled(values)} end)

      drawn =
        mixed
        |> Plot.new(%{x: :x, y: :y})
        |> GigSketch.geom_sketch_line(%{medium: :who})
        |> svg()

      assert drawn == svg(lines(%{medium: :who}))
    end

    test "draw their lines in the groups' order, however many" do
      numbers = Enum.to_list(1..40)

      rows = %{
        "x" => Enum.flat_map(numbers, fn _number -> [1, 2] end),
        "y" => Enum.flat_map(numbers, fn number -> [number, number] end),
        "line" => Enum.flat_map(numbers, fn number -> [number, number] end),
        "tool" =>
          Enum.flat_map(numbers, fn number -> List.duplicate(alternate_tool(number), 2) end)
      }

      plot =
        rows
        |> Plot.new(%{x: :x, y: :y, group: :line})
        |> GigSketch.geom_sketch_line(%{medium: :tool})
        |> Plot.scale_discrete_identity(:medium)

      assert ribbons(unkeyed(plot)) == List.flatten(List.duplicate([1.0, 0.25, 0.25], 20))
    end

    # Golden: ggsketch 2.0.0, one ink ribbon for a line whose medium changes along it.
    test "draw a line whose medium changes along it in its first row's" do
      plot = lines(%{medium: :who, group: {:constant, 1}})
      assert ribbons(unkeyed(plot)) == [1.0]
    end

    test "of segments draw each in its own medium, and as rough as its row, in one group" do
      plot = fn mapping ->
        %{x: :x, y: :y, xend: {:constant, 2}, yend: :y, group: {:constant, 1}}
        |> Map.merge(mapping)
        |> then(fn mapping -> sketched(:geom_sketch_segment, mapping, []) end)
      end

      # The three at x = 2 have no length: ink draws a dot for its one, a marker nothing for its.
      drawn = fn mapping ->
        mapping
        |> plot.()
        |> Plot.scale_discrete_identity(:medium)
        |> unkeyed()
      end

      both = drawn.(%{medium: :tool, roughness: :weight})

      assert ribbons(drawn.(%{medium: :tool})) == [1.0, 1.0, 0.25, 0.25, 0.25, 0.25]
      assert ribbons(both) == [1.0, 1.0, 0.25, 0.25, 0.25, 0.25]
      refute both == drawn.(%{medium: :tool})
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), layer_data(): one group of no key, chalk, the
    # mapping, the layer's own or the plot's, dropped.
    test "given a medium draw every line in it, whatever is mapped, and split nothing by it" do
      plotwide = Plot.new(@rows, %{x: :x, y: :y, medium: :who})

      for plot <- [
            lines(%{medium: :who}, medium: :chalk),
            GigSketch.geom_sketch_line(plotwide, medium: :chalk)
          ] do
        assert media(plot) == [:chalk]
        assert svg(plot) == svg(lines(%{}, medium: :chalk))
      end
    end

    test "that map none hold their own in every row, the pen unless given" do
      assert media(lines(%{})) == [:pen]
      assert media(lines(%{}, medium: :brush)) == [:brush]
    end

    # Golden: ggsketch 2.0.0 warns "Ignoring unknown aesthetics: medium" for each.
    test "of other marks take none" do
      for function <- [:geom_sketch_smooth, :geom_sketch_polygon, :geom_sketch_point] do
        error =
          assert_raise ArgumentError, fn ->
            sketched(function, %{x: :x, y: :y, medium: :who}, [])
          end

        assert Exception.message(error) =~ ":medium"
      end
    end
  end

  describe "a line's medium" do
    test "missing or outside the scale's limits is refused, unless na_value: gives one" do
      limited = fn options ->
        %{medium: :who}
        |> lines()
        |> GigSketch.scale_medium_discrete([limits: ["q", "p"]] ++ options)
      end

      for plot <- [lines(%{medium: :gap}), limited.([])] do
        error = assert_raise ArgumentError, fn -> svg(plot) end
        assert Exception.message(error) =~ "nil"
        assert Exception.message(error) =~ "na_value:"
      end

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), limits = c("q", "p"), na.value = "spray".
      assert media(limited.(na_value: :spray)) == [:fountain_pen, :ink, :spray]
      assert svg(limited.(na_value: :spray)) =~ "<circle"
    end

    test "that is none of the media is refused, naming it" do
      plot =
        %{medium: :who}
        |> lines()
        |> Plot.scale_discrete_identity(:medium)

      error = assert_raise ArgumentError, fn -> svg(plot) end
      assert Exception.message(error) =~ ~s("p")
      assert Exception.message(error) =~ ":fountain_pen"
      refute Exception.message(error) =~ "na_value:"
    end

    test "may be missing where the line has no place, and is not drawn" do
      rows = %{@rows | "y" => [1.0, 1.4, 1.2, nil, nil, nil, 3.0, 3.6, 3.3]}

      plot =
        rows
        |> Plot.new(%{x: :x, y: :y})
        |> GigSketch.geom_sketch_line(%{medium: :gap})

      assert ribbons(unkeyed(plot)) == [1.0, 1.0]
    end
  end

  describe "the scale" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1): twelve values' media, and layer_data() with
    # media = c("brush", "ink", "chalk") and c("pen", "ink", "chalk").
    test "hands out every medium but the pen, or those given, in order" do
      names = Enum.map(1..12, fn number -> String.pad_leading("#{number}", 2, "0") end)

      rows = %{
        "x" => List.flatten(List.duplicate([1, 2], 12)),
        "y" => Enum.flat_map(1..12, fn number -> [number, number] end),
        "who" => Enum.flat_map(names, fn name -> [name, name] end)
      }

      plot =
        rows
        |> Plot.new(%{x: :x, y: :y})
        |> GigSketch.geom_sketch_line(%{medium: :who})

      given = fn media ->
        media(GigSketch.scale_medium_discrete(lines(%{medium: :who}), media: media))
      end

      assert media(plot) == @ggsketch_order
      assert media(GigSketch.scale_medium_discrete(plot)) == @ggsketch_order
      assert given.([:brush, :ink, :chalk]) == [:brush, :ink, :chalk]
      assert given.([:pen, :ink, :chalk]) == [:pen, :ink, :chalk]
    end

    # ggsketch hands the media out again from the first, with a warning.
    test "refuses more values than it has media" do
      plot = GigSketch.scale_medium_discrete(lines(%{medium: :who}), media: [:brush, :ink])
      error = assert_raise ArgumentError, fn -> svg(plot) end
      assert Exception.message(error) =~ "3 levels"
      assert Exception.message(error) =~ "[:brush, :ink]"
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), scale_discrete_manual("medium", values =
    # c(r = "pen", p = "ink", q = "spray")), and scale_discrete_identity() over a column of names.
    test "gives way to one by hand, by value or by the media's own names" do
      by_value = %{"r" => :pen, "p" => :ink, "q" => :spray}

      manual =
        %{medium: :who}
        |> lines()
        |> Plot.scale_discrete_manual(:medium, values: by_value)

      identity =
        %{medium: :tool}
        |> lines()
        |> Plot.scale_discrete_identity(:medium)

      assert media(manual) == [:ink, :spray, :pen]
      assert ribbons(unkeyed(identity)) == [1.0, 0.25, 0.25]
      assert strokes(unkeyed(identity)) == 2
    end

    test "has none for numbers" do
      error = assert_raise ArgumentError, fn -> Giggly.layer_data(lines(%{medium: :weight})) end
      assert Exception.message(error) =~ ":medium"
      assert Exception.message(error) =~ "weight"
    end

    test "refuses media that are no list of them" do
      for media <- [[], :ink, [:biro], [:ink, :biro], ["ink"], %{"p" => :ink}] do
        error =
          assert_raise NimbleOptions.ValidationError, fn ->
            GigSketch.scale_medium_discrete(lines(%{}), media: media)
          end

        assert {error.key, error.value} == {:media, media}
        assert Exception.message(error) =~ "got: " <> inspect(media)
        assert Exception.message(error) =~ ":fountain_pen"
      end
    end

    test "refuses what is no plot, and options that are no list" do
      for arguments <- [[%{}, []], [lines(%{}), %{media: [:ink]}]] do
        error =
          assert_raise FunctionClauseError, fn ->
            apply(GigSketch, :scale_medium_discrete, arguments)
          end

        assert {error.module, error.function} == {GigSketch, :scale_medium_discrete}
      end
    end

    test "refuses a palette and an option it does not know, and names itself" do
      error =
        assert_raise ArgumentError, fn ->
          GigSketch.scale_medium_discrete(lines(%{}), palette: {:manual, [:ink]})
        end

      assert Exception.message(error) =~ "GigSketch.scale_medium_discrete/2 "
      assert Exception.message(error) =~ "palette:"

      assert_raise NimbleOptions.ValidationError, ~r/meda/, fn ->
        GigSketch.scale_medium_discrete(lines(%{}), meda: [:ink])
      end

      # A refusal of Giggly's names the function called.
      error =
        assert_raise ArgumentError, fn ->
          GigSketch.scale_medium_discrete(lines(%{}), breaks: ["p", "q"], labels: ["one"])
        end

      assert Exception.message(error) =~ "GigSketch.scale_medium_discrete/2 "
    end
  end

  describe "the legend" do
    # ggsketch draws none unless a colour is mapped alike, though its documentation gives it one,
    # and then its keys are all alike. Here each shows its medium: after the lines, an ink's one
    # ribbon, the pen's two strokes and a marker's two ribbons.
    test "is drawn unless the scale says not, each key in its medium" do
      plot = lines(%{medium: :who})
      media = [media: [:ink, :pen, :marker]]
      keyed = plot |> GigSketch.scale_medium_discrete(media) |> svg()
      none = plot |> GigSketch.scale_medium_discrete([guide: :none] ++ media) |> svg()

      assert svg(plot) =~ ">who</text>"
      assert keyed =~ ">who</text>"
      refute none =~ ">who</text>"
      assert ribbons(none) == [1.0, 0.25, 0.25]
      assert ribbons(keyed) == [1.0, 0.25, 0.25, 1.0, 0.25, 0.25]
      assert strokes(keyed) == 2 + 2
    end

    test "is one with a colour's mapped alike, and none where the layer is given a medium" do
      titles = fn plot -> length(Regex.scan(~r/>who<\/text>/, svg(plot))) end

      assert titles.(lines(%{medium: :who, color: :who})) == 1
      assert titles.(lines(%{medium: :who}, medium: :ink)) == 0
    end
  end

  # Ink for an odd number, a marker for an even one.
  defp alternate_tool(number) when rem(number, 2) == 1, do: "ink"
  defp alternate_tool(_number), do: "marker"

  # Every third value from the first, then from the second, then from the third.
  defp shuffled(values) do
    values
    |> Enum.chunk_every(3)
    |> Enum.zip_with(fn values -> values end)
    |> List.flatten()
  end
end

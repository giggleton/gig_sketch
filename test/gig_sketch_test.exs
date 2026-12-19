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

    test "a bar's width: is every bar's, as geom_col/3 takes it" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      assert positions(GigSketch.geom_sketch_col(plot, width: 0.4)) ==
               positions(Plot.geom_col(plot, width: 0.4, position: :stack))

      counted = Plot.new(@groups, %{x: :x})

      assert positions(GigSketch.geom_sketch_bar(counted, width: 0.4)) ==
               positions(Plot.geom_bar(counted, width: 0.4))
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

    test "a bar refuses a width: that is not a number above 0, naming its function" do
      plot = Plot.new(@groups, %{x: :x, y: :y})

      for width <- [0, -1, "wide"] do
        assert_raise ArgumentError, ~r/^GigSketch.geom_sketch_col\/3 takes a width:/, fn ->
          GigSketch.geom_sketch_col(plot, width: width)
        end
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
        fill_weight: 0.5
      ]

      sketch = SketchGeom.sketch(options)

      assert %Sketch{sketch | fill_weight: :checked} == %Sketch{
               roughness: 2,
               bowing: 3,
               passes: 1,
               seed: 7,
               fill_style: :cross_hatch,
               hachure_angle: 30,
               hachure_gap: 72.0,
               fill_weight: :checked
             }

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), probe 6: fill_weight 0.5 draws hachure
      # lines 1.07 points wide, a line width in R's millimetres.
      assert_in_delta sketch.fill_weight, 1.067, 0.001
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), each function's formals: a point half as
    # rough as the other marks.
    test "a point is half as rough as the other marks unless told otherwise" do
      roughness = fn module -> Keyword.fetch!(module.options(), :roughness)[:default] end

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

  describe "theme_sketch/2" do
    @plot Plot.new(%{"x" => [1.0, 2.0], "y" => [3.0, 4.0]}, %{x: :x, y: :y})

    test "given its options alone, returns the theme a plot takes" do
      assert svg(Plot.theme(GigSketch.geom_sketch_point(@plot), GigSketch.theme_sketch(seed: 2))) ==
               svg(GigSketch.theme_sketch(GigSketch.geom_sketch_point(@plot), seed: 2))
    end

    test "draws its frame by hand only with rough_frame" do
      plain = @plot |> GigSketch.theme_sketch() |> Map.fetch!(:theme)

      rough =
        @plot |> GigSketch.theme_sketch(rough_frame: true, roughness: 1) |> Map.fetch!(:theme)

      styles = fn theme ->
        for {element, look} <- theme.settings,
            is_map(look),
            Map.has_key?(look, :style),
            into: %{},
            do: {element, Map.fetch!(look, :style)}
      end

      assert styles.(plain) == %{}

      # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), theme_sketch(rough_frame = TRUE,
      # roughness = 1): the ticks bow as much as they are rough, the frames 0.6 as much.
      assert Map.new(styles.(rough), fn {element, style} ->
               {element, {style.roughness, style.bowing}}
             end) ==
               %{
                 axis_ticks: {1, 1},
                 legend_ticks: {1, 1},
                 panel_border: {1, 0.6},
                 legend_frame: {1, 0.6}
               }
    end

    test "refuses an option it does not know" do
      assert_raise NimbleOptions.ValidationError, ~r/paper/, fn ->
        GigSketch.theme_sketch(paper: :grid)
      end
    end
  end
end

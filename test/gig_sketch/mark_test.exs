defmodule GigSketch.MarkTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot

  # The marks round groups, geom_sketch_mark_circle/3, _ellipse/3, _rect/3 and _hull/3, drawn by
  # gig_sketch's own geom, `GigSketch.SketchMark`. Every golden is ggsketch 2.0.0's (ggplot2 4.0.3,
  # R 4.6.1), its extents probe1.R's and probe2.R's layer_data() and its corners read from their
  # drawings, 10 in by 8 in on a panel running 0 to 10 across and 0 to 8 up, 72 points to the unit,
  # as these plots are; a change to how a ring is worked out or placed moves them. At roughness 0 a
  # stroke's points between its corners move with the seed, so a mark is compared by its corners.

  @three [{3, 3}, {5, 3}, {4, 5}]
  @skew [{3, 3}, {3.2, 3.4}, {3.1, 4}, {6, 5}]
  @quad [{2, 2}, {6, 2.5}, {6.5, 5}, {3, 6}, {4, 4}]
  @level [{2, 4}, {4, 4}, {5, 4}]
  @upright [{4, 2}, {4, 5}]
  @same [{4, 4}, {4, 4}]
  @flat [roughness: 0, n_passes: 1]

  defp mark(plot, shape, options) do
    case shape do
      :circle -> GigSketch.geom_sketch_mark_circle(plot, options)
      :ellipse -> GigSketch.geom_sketch_mark_ellipse(plot, options)
      :rect -> GigSketch.geom_sketch_mark_rect(plot, options)
      :hull -> GigSketch.geom_sketch_mark_hull(plot, options)
    end
  end

  # A plot of some points, each `{x, y}` or `{x, y, group}`.
  defp plot([{_x, _y} | _rest] = points) do
    {xs, ys} = Enum.unzip(points)
    Plot.new(%{"x" => xs, "y" => ys}, %{x: :x, y: :y})
  end

  defp plot([{_x, _y, _group} | _rest] = points) do
    columns = %{
      "x" => Enum.map(points, fn {x, _y, _group} -> x end),
      "y" => Enum.map(points, fn {_x, y, _group} -> y end),
      "group" => Enum.map(points, fn {_x, _y, group} -> group end)
    }

    Plot.new(columns, %{x: :x, y: :y, group: :group})
  end

  defp column(plot, name), do: plot |> Giggly.layer_data() |> DataFrame.pull(name)

  # The extent written in a layer's first row.
  defp extent(plot),
    do: Enum.map([:xmin, :xmax, :ymin, :ymax], fn name -> plot |> column(name) |> hd() end)

  defp assert_near(values, goldens, within) do
    assert length(values) == length(goldens)

    Enum.zip_with(values, goldens, fn value, golden -> assert_in_delta value, golden, within end)
  end

  # A plot drawn at the probes' size, bare, on the probes' panel.
  defp svg(plot) do
    plot
    |> Plot.theme_void()
    |> Plot.coord_cartesian(xlim: {0, 10}, ylim: {0, 8}, expand: false)
    |> drawn()
  end

  defp drawn(plot) do
    plot
    |> Giggly.to_svg(width: 960, height: 768)
    |> IO.iodata_to_binary()
  end

  # Each polyline of nine points or more, an outline rather than a hatch line: its points, in the
  # panel's units, and its style.
  defp outlines(svg) do
    ~r/<polyline points='([^']*)' style='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [points, style] -> {places(points), style} end)
    |> Enum.filter(fn {places, _style} -> length(places) >= 9 end)
  end

  defp places(points) do
    points
    |> String.split()
    |> Enum.map(fn pair ->
      [x, y] = String.split(pair, ",")
      {String.to_float(x) / 72, (576 - String.to_float(y)) / 72}
    end)
  end

  defp passes?(places, {corner_x, corner_y}) do
    Enum.any?(places, fn {x, y} ->
      abs(x - corner_x) < 0.0003 and abs(y - corner_y) < 0.0003
    end)
  end

  describe "the axes" do
    # Golden: probe1.R and probe2.R's extents.
    test "cover a circle as wide as the longer way, through the extent's corners" do
      goldens = [
        {@three, 0, [2.587544, 5.414214, 2.586226, 5.413774]},
        {@three, 0.05, [2.516922, 5.484924, 2.515537, 5.484463]},
        {@skew, 0.05, [2.275382, 6.727386, 1.773306, 6.226694]},
        {@quad, 0, [1.071975, 7.431981, 0.8190085, 7.180991]}
      ]

      for {points, expand, golden} <- goldens,
          do:
            assert_near(
              points |> plot() |> mark(:circle, expand: expand) |> extent(),
              golden,
              1.0e-6
            )
    end

    test "cover an ellipse and a rectangle as wide and as tall as their points" do
      goldens = [
        {:ellipse, @skew, 0, [2.381317, 6.62132, 2.586226, 5.413774]},
        {:ellipse, @quad, 0.05, [0.9130737, 7.59108, 1.031075, 6.968925]},
        {:rect, @skew, 0, [3, 6, 3, 5]},
        {:rect, @quad, 0.05, [1.8875, 6.6125, 1.9, 6.1]}
      ]

      for {shape, points, expand, golden} <- goldens,
          do:
            assert_near(
              points |> plot() |> mark(shape, expand: expand) |> extent(),
              golden,
              1.0e-6
            )
    end

    test "cover points in a line half as far the other way, and points at one place by 1 and 0.5" do
      goldens = [
        {:rect, @level, [2, 5, 3.25, 4.75]},
        {:rect, @upright, [3.25, 4.75, 2, 5]},
        {:rect, @same, [3.5, 4.5, 3.75, 4.25]},
        {:ellipse, @level, [1.381317, 5.62132, 2.93967, 5.06033]},
        {:circle, @upright, [1.881317, 6.12132, 1.379339, 5.620661]},
        {:circle, @same, [3.293772, 4.707107, 3.293113, 4.706887]}
      ]

      for {shape, points, golden} <- goldens,
          do: assert_near(points |> plot() |> mark(shape, expand: 0) |> extent(), golden, 1.0e-6)
    end

    test "are left to the points by a hull" do
      frame = @quad |> plot() |> mark(:hull, []) |> Giggly.layer_data()
      refute :xmin in DataFrame.names(frame)
    end

    test "cover each group's own mark, 0.05 larger unless told" do
      points = [{1, 1, "a"}, {3, 5, "a"}, {6, 2, "b"}, {10, 4, "b"}]

      assert_near(
        points |> plot() |> mark(:rect, []) |> column(:xmax),
        [3.05, 3.05, 10.1, 10.1],
        1.0e-9
      )
    end

    # ggsketch writes one extent for a group in every panel; each panel here covers its own mark.
    test "cover the part of a group in each panel" do
      plot =
        %{"x" => [1, 3, 6, 10], "y" => [1, 5, 2, 4], "panel_of" => ["a", "a", "b", "b"]}
        |> Plot.new(%{x: :x, y: :y})
        |> GigSketch.geom_sketch_mark_rect(expand: 0)
        |> Plot.facet_wrap(:panel_of)

      assert column(plot, :xmin) == [1.0, 1.0, 6.0, 6.0]
      assert column(plot, :xmax) == [3.0, 3.0, 10.0, 10.0]
    end

    # ggsketch's setup stops with an error at a missing point and at a lone one beside other groups.
    test "leave out a point missing its x or y, and a group of one point" do
      missing = [{3, 3}, {5, 3}, {4, 5}, {nil, 1}, {9, nil}]
      assert missing |> plot() |> mark(:rect, expand: 0) |> extent() == [3.0, 5.0, 3.0, 5.0]

      lone = [{3, 3, "a"}, {5, 5, "a"}, {8, 6, "b"}]
      assert lone |> plot() |> mark(:rect, expand: 0) |> column(:xmax) == [5.0, 5.0, nil]
    end
  end

  describe "a mark" do
    # Golden: probe1.R's drawings of the skewed points and the quadrilateral's.
    test "is drawn round its points: a rectangle's corners, a hull's, an oval's right" do
      corners = [
        {:rect, @skew, 0.05, [{2.925, 2.95}, {6.075, 2.95}, {6.075, 5.05}, {2.925, 5.05}]},
        {:hull, @quad, 0, [{2, 2}, {6, 2.5}, {6.5, 5}, {3, 6}]},
        {:hull, @quad, 0.05, [{6.08125, 2.43125}, {1.88125, 1.90625}, {6.60625, 5.05625}]},
        {:circle, @three, 0.5, [{6.121389, 4.0}]},
        {:ellipse, @skew, 0.05, [{6.727361, 4.0}]}
      ]

      for {shape, points, expand, goldens} <- corners do
        svg = points |> plot() |> mark(shape, [expand: expand] ++ @flat) |> svg()
        assert [{places, _style}] = outlines(svg)
        for golden <- goldens, do: assert(passes?(places, golden))
      end
    end

    test "goes round an oval through 63 places, as ggsketch's does" do
      svg = @three |> plot() |> mark(:circle, @flat) |> svg()
      assert [{places, _style}] = outlines(svg)
      assert length(places) == 127
    end

    test "round a hull leaves out points inside it, on its edges and drawn twice" do
      square = [{2, 2}, {4, 2}, {6, 2}, {6, 6}, {2, 6}, {4, 4}, {2, 2}, {2.0, 6.0}]
      plain = [{2, 2}, {6, 2}, {6, 6}, {2, 6}]
      options = [expand: 0.1] ++ @flat

      assert square |> plot() |> mark(:hull, options) |> svg() ==
               plain |> plot() |> mark(:hull, options) |> svg()
    end

    test "is not drawn round too few points" do
      for {shape, points} <- [
            {:circle, [{4, 4}]},
            {:ellipse, [{4, 4}]},
            {:rect, [{4, 4}]},
            {:hull, [{3, 3}, {5, 4}]},
            {:hull, [{4, 4}, {4, 4}, {4, 4}]}
          ],
          do: assert(points |> plot() |> mark(shape, []) |> svg() |> outlines() == [])
    end

    test "round three points in a line is a hull there and back" do
      assert [{places, _style}] =
               @level |> plot() |> mark(:hull, [expand: 0] ++ @flat) |> svg() |> outlines()

      assert Enum.min_max(Enum.map(places, fn {x, _y} -> x end)) == {2.0, 5.0}
      assert Enum.all?(places, fn {_x, y} -> y == 4.0 end)
    end

    test "leaves out a point missing its x or y" do
      for shape <- [:circle, :hull] do
        assert [{nil, 7}, {9, nil} | @three] |> plot() |> mark(shape, []) |> svg() ==
                 @three |> plot() |> mark(shape, []) |> svg()
      end
    end

    # Each corner is placed after the scale's transformation, as ggsketch's ring is worked out.
    test "is worked out in a transformed scale's own units" do
      plot =
        %{"x" => [1, 100], "y" => [2, 4]}
        |> Plot.new(%{x: :x, y: :y})
        |> Plot.scale_x_log10()
        |> GigSketch.geom_sketch_mark_rect(expand: 0.5)

      assert_near(extent(plot), [-0.5, 2.5, 1.5, 4.5], 1.0e-9)
    end
  end

  describe "a mark's look" do
    @looks %{
      "x" => [2, 4, 3, 6, 9, 8],
      "y" => [2, 2, 5, 3, 3, 6],
      "group" => ["a", "a", "a", "b", "b", "b"],
      "color" => ["#FF0000", "#0000FF", "#0000FF", "#00FF00", "#0000FF", "#0000FF"],
      "fill" => [nil, "#FFD700", "#FFD700", "#FFA500", "#FFD700", "#FFD700"]
    }

    # Golden: probe2.R's first_row.
    test "is its group's first row's, unfilled where that row has no fill" do
      svg =
        @looks
        |> Plot.new(%{x: :x, y: :y, group: :group, color: :color, fill: :fill})
        |> GigSketch.geom_sketch_mark_circle(@flat)
        |> Plot.scale_color_identity()
        |> Plot.scale_fill_identity()
        |> svg()

      assert [{_first, first}, {_second, second}] = outlines(svg)
      assert first =~ "stroke: #FF0000"
      assert second =~ "stroke: #00FF00"
      assert svg =~ "#FFA500"
      refute svg =~ "#FFD700"
    end

    test "is a black outline 0.5 mm wide and no fill unless given" do
      svg = @three |> plot() |> mark(:rect, n_passes: 1) |> svg()
      assert [{_places, style}] = outlines(svg)
      assert style =~ "stroke-width: 1.07; stroke: #000000; "
      assert length(Regex.scan(~r/<polyline/, svg)) == 1
    end

    test "takes a width, a line type, an alpha and a fill style" do
      options = [linewidth: 1, linetype: :dashed, alpha: 0.5, fill: "#FF0000", fill_style: :solid]
      svg = @three |> plot() |> mark(:rect, options ++ @flat) |> svg()

      assert [{_places, style}] = outlines(svg)
      assert style =~ "stroke-width: 2.13; stroke: #000000; stroke-opacity: 0.50;"
      assert style =~ "stroke-dasharray"
      assert svg =~ "fill: #FF0000; fill-opacity: 0.50;"
    end

    test "has no outline where its line is blank, its fill still drawn" do
      svg = @three |> plot() |> mark(:rect, [linetype: :blank, fill: "#FF0000"] ++ @flat) |> svg()
      assert outlines(svg) == []
      assert svg =~ "stroke: #FF0000"
    end
  end

  describe "a legend key" do
    defp legend(options) do
      %{
        "x" => [1, 3, 2, 6, 9, 8],
        "y" => [1, 2, 3, 5, 6, 7],
        "g" => ["a", "a", "a", "b", "b", "b"]
      }
      |> Plot.new(%{x: :x, y: :y, fill: :g, color: :g})
      |> GigSketch.geom_sketch_mark_rect(options ++ @flat)
      |> drawn()
    end

    # Golden: probe3.R's key: each key's square from (683.46, 280.89) to (696.59, 267.76), one
    # hatch line across it, dashed as the mark is.
    test "is a hatched square in the mark's looks, drawn without being asked for" do
      svg = legend(linewidth: 1, linetype: :dashed, alpha: 0.5)
      assert svg =~ "points='683.46,280.89 696.59,267.76 '"
      assert svg =~ "points='683.46,298.17 696.59,285.04 '"

      assert [_first, _second] =
               svg
               |> outlines()
               |> Enum.filter(fn {places, style} ->
                 length(places) == 9 and style =~ "stroke-width: 2.13;" and
                   style =~ "stroke-dasharray" and style =~ "stroke-opacity: 0.50"
               end)
    end

    # Golden: probe3.R's key_wide.
    test "grows with a line wider than the key" do
      svg = legend(linewidth: 8)
      assert svg =~ ~r/x='675\.99' y='260\.29' width='22\.68' height='22\.68'/
    end

    test "has no outline where its line is blank, and is filled as the marks are" do
      blank = legend(linetype: :blank)
      assert blank =~ "points='683.46,280.89 696.59,267.76 '"
      assert outlines(blank) == []

      # A second line across each key, the other way.
      count = fn svg -> length(Regex.scan(~r/<polyline points='6[89]\d\.\d+,/, svg)) end
      assert count.(legend(fill_style: :cross_hatch)) == count.(legend([])) + 2
    end
  end

  test "refuses an expand below 0, a corner_radius, and a layer without y" do
    for shape <- [:circle, :ellipse, :rect, :hull] do
      assert_raise NimbleOptions.ValidationError, ~r/expand/, fn ->
        @three |> plot() |> mark(shape, expand: -0.1)
      end

      assert_raise NimbleOptions.ValidationError, ~r/corner_radius/, fn ->
        @three |> plot() |> mark(shape, corner_radius: 0.5)
      end

      assert_raise ArgumentError, ~r/geom_sketch_mark_#{shape}.*y/s, fn ->
        %{"x" => [1, 2]} |> Plot.new(%{x: :x}) |> mark(shape, []) |> Giggly.to_svg()
      end
    end
  end
end

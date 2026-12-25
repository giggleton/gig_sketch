defmodule GigSketch.PressureTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Drawing.{Circle, Line, Segment}
  alias Giggly.Plot
  alias GigSketch.{Medium, Rough, Sketch}

  # `pressure` mapped from the data (`GigSketch.Pressure`): the layers that take it, its scale, and
  # each line and legend key as wide as it is pressed.

  # One level line of five places, evenly apart, from one side of the panel to the other.
  @rows %{
    "x" => [0, 1, 2, 3, 4],
    "y" => [0, 0, 0, 0, 0],
    "force" => [0, 1, 2, 3, 4],
    "middle_gap" => [0, 1, nil, 3, 4],
    "first_gap" => [nil, 1, 2, 3, 4],
    "last_gap" => [0, 1, 2, 3, nil],
    "one" => [nil, nil, 2, nil, nil],
    "none" => [nil, nil, nil, nil, nil],
    "below" => [1, 1, -2, 1, 1],
    "day" => [~D[2026-01-01], ~D[2026-01-02], ~D[2026-01-03], ~D[2026-01-04], ~D[2026-01-05]],
    "name" => ["a", "b", "c", "d", "e"]
  }

  @spread %{
    "x" => [1.0, 2.0, 3.0, 1.0, 2.0, 3.0, 1.0, 2.0, 3.0],
    "y" => [1.0, 1.4, 1.2, 2.0, 2.5, 2.1, 3.0, 3.6, 3.3],
    "row" => [1, 1, 1, 2, 2, 2, 3, 3, 3]
  }

  # Every layer that takes a mapped pressure: its function, its mapping, and its own options.
  @layers [
    {:geom_sketch_line, %{x: :x, y: :y, group: :row}, []},
    {:geom_sketch_path, %{x: :x, y: :y, group: :row}, []},
    {:geom_sketch_freqpoly, %{x: :y}, [bins: 3]},
    {:geom_sketch_function, %{}, [fun: &Function.identity/1]},
    {:geom_sketch_contour, %{x: :x, y: :row, z: :y}, [bins: 3]},
    {:geom_sketch_density_2d, %{x: :x, y: :y}, []},
    {:geom_sketch_qq_line, %{sample: :y}, []}
  ]

  # A line 4 mm wide, in points.
  @line_width 4 * 72.27 / 25.4 * 0.75
  # The points round half a round tip.
  @tip 6

  defp pressed(mapping, options \\ [], rows \\ @rows) do
    rows
    |> Plot.new(%{x: :x, y: :y})
    |> GigSketch.geom_sketch_path(mapping, [linewidth: 4, roughness: 0, bowing: 0] ++ options)
  end

  # Pressed from half the line's width to twice it.
  defp doubled(plot), do: GigSketch.scale_pressure_continuous(plot, range: {0.5, 2})

  defp svg(plot) do
    plot
    |> Giggly.to_svg()
    |> IO.iodata_to_binary()
  end

  # The marks alone, the panel filling the drawing.
  defp bare(plot) do
    plot
    |> Plot.theme_void()
    |> Plot.theme(legend_position: :none)
    |> svg()
  end

  defp ribbons(svg) do
    ~r/<polygon points='([^']*)'/
    |> Regex.scan(svg, capture: :all_but_first)
    |> Enum.map(fn [points] ->
      points
      |> String.split()
      |> Enum.map(fn point -> point |> String.split(",") |> Enum.map(&number/1) end)
      |> Enum.map(&List.to_tuple/1)
    end)
  end

  defp number(text) do
    {number, ""} = Float.parse(text)
    number
  end

  # A round-tipped ribbon's middle at each of its places, and its width there.
  defp places(points, tip \\ @tip) do
    count = div(length(points) - 2 * tip, 2)
    left = Enum.take(points, count)

    right =
      points
      |> Enum.slice(count + tip, count)
      |> Enum.reverse()

    Enum.zip_with(left, right, fn {left_x, left_y} = left, {right_x, right_y} = right ->
      {{(left_x + right_x) / 2, (left_y + right_y) / 2}, distance(left, right)}
    end)
  end

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)

  # A level ribbon's widths, in widths of the line, at each eighth of its length.
  defp eighths(points) do
    places = Enum.map(places(points), fn {{x, _y}, width} -> {x, width / @line_width} end)
    {first, _width} = hd(places)
    {last, _width} = List.last(places)

    Enum.map(0..8, fn eighth ->
      x = first + (last - first) * eighth / 8

      {{before, narrow}, {past, wide}} =
        places
        |> Enum.zip(tl(places))
        |> Enum.find(fn {_from, {to, _width}} -> to >= x - 0.01 end)

      narrow + (wide - narrow) * (x - before) / (past - before)
    end)
  end

  defp assert_close(ours, theirs, within) do
    assert length(ours) == length(theirs)

    ours
    |> Enum.zip(theirs)
    |> Enum.each(fn {ours, theirs} -> assert_in_delta(ours, theirs, within) end)
  end

  defp pressures(plot) do
    plot
    |> Giggly.layer_data()
    |> DataFrame.pull(:pressure)
  end

  describe "the layers" do
    # A pressure of 2 all along, under the pen: each line is a ribbon for each of its two passes,
    # twice as wide as the line from end to end.
    test "each that takes pressure draws its lines as wide as it says" do
      for {function, mapping, options} <- @layers do
        plot = fn mapping ->
          options = [linewidth: 4, roughness: 0, bowing: 0] ++ options

          GigSketch
          |> apply(function, [Plot.new(@spread, %{x: :x}), mapping, options])
          |> Plot.scale_continuous_identity(:pressure)
          |> bare()
        end

        drawn = ribbons(plot.(Map.put(mapping, :pressure, {:constant, 2})))
        lines = length(Regex.scan(~r/<polyline/, plot.(mapping)))

        assert ribbons(plot.(mapping)) == []
        assert {function, length(drawn)} == {function, lines}

        for ribbon <- drawn do
          {_place, width} = hd(places(ribbon))
          assert_in_delta width, 2 * @line_width, 0.03
        end
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), geom_sketch_contour() of this pyramid mapping
    # after_stat(level), layer_data()'s pressures.
    test "press each contour as hard as its level" do
      places = for y <- 1..9, x <- 1..9, do: {x, y, 5 - max(abs(x - 5), abs(y - 5))}

      rows = %{
        "x" => Enum.map(places, fn {x, _y, _z} -> x end),
        "y" => Enum.map(places, fn {_x, y, _z} -> y end),
        "z" => Enum.map(places, fn {_x, _y, z} -> z end)
      }

      plot =
        rows
        |> Plot.new(%{x: :x, y: :y, z: :z})
        |> GigSketch.geom_sketch_contour(%{pressure: {:after_stat, [:level]}},
          breaks: [1.5, 2.5, 3.5]
        )

      assert_close(Enum.uniq(pressures(plot)), [0.2, 0.9, 1.6], 1.0e-9)
    end

    # Golden: ggsketch 2.0.0 warns "Ignoring unknown aesthetics: pressure" for each.
    test "of other marks take none, and a plot's own is passed over" do
      for {function, mapping} <- [
            geom_sketch_step: %{},
            geom_sketch_segment: %{xend: :y, yend: :x},
            geom_sketch_smooth: %{},
            geom_sketch_point: %{}
          ] do
        plot = fn mapping, own ->
          @spread
          |> Plot.new(Map.merge(%{x: :x, y: :y}, mapping))
          |> then(fn plot -> apply(GigSketch, function, [plot, own, []]) end)
        end

        error =
          assert_raise ArgumentError, fn -> plot.(%{}, Map.put(mapping, :pressure, :row)) end

        assert Exception.message(error) =~ ":pressure"
        assert bare(plot.(%{pressure: :row}, mapping)) == bare(plot.(%{}, mapping))
      end
    end
  end

  describe "a pressed line" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1): the widths of the first ribbon of
    # geom_sketch_line(aes(pressure = w), linewidth = 4, roughness = 0, bowing = 0) with
    # range = c(0.5, 2), at each eighth of it, in widths of the line.
    test "changes evenly from row to row, over a row whose pressure is missing" do
      even = [0.499, 0.688, 0.874, 1.063, 1.249, 1.436, 1.626, 1.813, 2.001]

      for {column, theirs} <- [
            force: even,
            middle_gap: even,
            first_gap: [0.499, 0.499, 0.499, 0.751, 1.0, 1.249, 1.5, 1.75, 2.001],
            last_gap: [0.499, 0.75, 1.0, 1.25, 1.5, 1.75, 2.001, 2.001, 2.001]
          ] do
        drawn = %{pressure: column} |> pressed() |> doubled() |> bare() |> ribbons()

        assert length(drawn) == 2
        for ribbon <- drawn, do: assert_close(eighths(ribbon), theirs, 0.004)
      end
    end

    test "takes a pressure of NaN as a missing one" do
      drawn = fn force ->
        %{pressure: :force}
        |> pressed([], %{@rows | "force" => force})
        |> Plot.scale_continuous_identity(:pressure)
        |> bare()
      end

      assert drawn.([0.0, 1.0, :nan, 3.0, 4.0]) == drawn.([0.0, 1.0, nil, 3.0, 4.0])
    end

    # Golden: ggsketch 2.0.0, as above, the rows at x of 0, 1, 1, 2 and 4: the two in one place are
    # pressed at their mean, and each row is at its share of the line's length.
    test "is pressed at the mean of rows in one place, each at its share of the length" do
      rows = %{@rows | "x" => [0, 1, 1, 2, 4]}

      [ribbon | _rest] =
        %{pressure: :force} |> pressed([], rows) |> doubled() |> bare() |> ribbons()

      assert_close(
        eighths(ribbon),
        [0.499, 0.781, 1.061, 1.344, 1.626, 1.718, 1.812, 1.907, 2.001],
        0.004
      )
    end

    # ggsketch fails here ("need at least two non-NA values to interpolate").
    test "of one known pressure is pressed so all along" do
      [ribbon | _rest] = %{pressure: :one} |> pressed() |> doubled() |> bare() |> ribbons()
      # The one value there is falls in the middle of its scale's range.
      assert_close(eighths(ribbon), List.duplicate(1.25, 9), 0.004)
    end

    # Golden: ggsketch 2.0.0 draws the pen's two polylines.
    test "of no known pressure is drawn as though none were mapped" do
      plot =
        %{pressure: :none}
        |> pressed()
        |> Plot.scale_continuous_identity(:pressure)

      assert svg(plot) == svg(pressed(%{}))
    end

    test "takes nothing from a row of no place, whatever its pressure" do
      drawn = fn mapping, y, force ->
        rows = %{"x" => [0, 1, 2, 3, 4], "y" => y, "force" => force}
        plot = pressed(mapping, [], rows)
        svg(Plot.scale_continuous_identity(plot, :pressure))
      end

      for {y, force} <- [
            {[0, 0, 0, 0, nil], [nil, nil, nil, nil, 3]},
            {[0, 0, 0, 0, nil], [nil, nil, nil, nil, -1]},
            {[nil, nil, nil, nil, nil], [1, 2, 3, 4, 5]}
          ] do
        assert drawn.(%{pressure: :force}, y, force) == drawn.(%{}, y, force)
      end
    end

    # Golden: ggsketch 2.0.0: range = c(0, 0) draws two ribbons of no width.
    test "may be pressed to nothing" do
      plot =
        %{pressure: :force}
        |> pressed()
        |> GigSketch.scale_pressure_continuous(range: {0, 0})

      drawn = ribbons(bare(plot))
      assert length(drawn) == 2
      for ribbon <- drawn, do: assert_close(eighths(ribbon), List.duplicate(0.0, 9), 0.004)
    end

    # Golden: ggsketch 2.0.0, coord_radial(expand = FALSE): 0.5 at the start, 2 at the row three
    # quarters round, and down again, evenly along the arc, not stepped from row to row.
    test "changes evenly along its curve in polar coordinates" do
      rows = %{"x" => [0, 3, 3.9], "y" => [1, 1, 1], "force" => [0, 1, 0]}

      [ribbon | _rest] =
        %{pressure: :force}
        |> pressed([], rows)
        |> doubled()
        |> Plot.coord_radial()
        |> Plot.xlim(0, 4)
        |> Plot.ylim(0, 1.2)
        |> bare()
        |> ribbons()

      places = places(ribbon)
      middles = Enum.map(places, fn {middle, _width} -> middle end)
      lengths = [0.0 | Enum.scan(Enum.zip_with(middles, tl(middles), &distance/2), &Kernel.+/2)]
      total = List.last(lengths)

      # The row at 3 of 3.9 is ten thirteenths along.
      expected =
        Enum.map(lengths, fn length ->
          share = length / total * 13
          if share <= 10, do: 0.5 + 1.5 * share / 10, else: 2 - 1.5 * (share - 10) / 3
        end)

      ours = Enum.map(places, fn {_middle, width} -> width / @line_width end)
      assert_close(ours, expected, 0.03)
    end

    # Giggly breaks a line where a row has no place; ggsketch joins across it. Each piece keeps its
    # own rows' pressures, the first's 0.5 to 0.875 and the last's 1.625 to 2.
    test "broken where a row has no place keeps each piece's own rows'" do
      rows = %{@rows | "y" => [0, 0, nil, 0, 0]}
      drawn = %{pressure: :force} |> pressed([], rows) |> doubled() |> bare() |> ribbons()

      assert_close(ends(drawn), [0.5, 0.875, 0.5, 0.875, 1.625, 2.0, 1.625, 2.0], 0.004)
    end

    # Two lone rows between breaks draw nothing, though one stands where the line drawn starts.
    test "passes over rows that draw nothing" do
      rows = %{
        "x" => [0, 1, 2, 1, 0, 4],
        "y" => [0, nil, 0, nil, 0, 0],
        "force" => [4, 4, 4, 4, 0, 2]
      }

      drawn =
        %{pressure: :force} |> pressed([n_passes: 1], rows) |> doubled() |> bare() |> ribbons()

      assert_close(ends(drawn), [0.5, 1.25], 0.004)
    end

    # Giggly draws a line whose colour changes a segment at a time, each a ribbon of its own.
    test "whose colour changes is pressed on from segment to segment" do
      drawn =
        %{pressure: :force, colour: :force}
        |> pressed(n_passes: 1)
        |> doubled()
        |> bare()
        |> ribbons()

      assert_close(ends(drawn), [0.5, 0.875, 0.875, 1.25, 1.25, 1.625, 1.625, 2.0], 0.004)
    end

    test "drawn twice over one place, either side of a break, is pressed as each piece's rows" do
      rows = %{"x" => [0, 4, 2, 0, 4], "y" => [0, 0, nil, 0, 0], "force" => [0, 4, 2, 4, 0]}

      drawn =
        %{pressure: :force}
        |> pressed([n_passes: 1], rows)
        |> doubled()
        |> bare()
        |> ribbons()

      assert_close(ends(drawn), [0.5, 2.0, 2.0, 0.5], 0.004)
    end

    test "is one of a panel's, each group pressed as its own rows say" do
      # The last line's one known pressure is its own at both ends, whatever the line before's is.
      rows = %{
        "x" => [0, 4, 0, 4, 0, 4, 0, 4],
        "y" => [1, 1, 2, 2, 3, 3, 4, 4],
        "force" => [0, 4, nil, nil, 0, 4, nil, 0],
        "row" => [1, 1, 2, 2, 3, 3, 4, 4]
      }

      drawn =
        %{pressure: :force, group: :row} |> pressed([n_passes: 1], rows) |> doubled() |> bare()

      assert_close(ends(ribbons(drawn)), [0.5, 2.0, 0.5, 2.0, 0.5, 0.5], 0.004)
      assert length(Regex.scan(~r/<polyline/, drawn)) == 1
    end

    # Golden: ggsketch 2.0.0, n_passes = 1, 2 and 3: as many ribbons; dashes ignored.
    test "is a ribbon for each of the pen's passes, whatever its dashes" do
      count = fn options -> length(ribbons(bare(pressed(%{pressure: :force}, options)))) end

      assert Enum.map([1, 2, 3], fn passes -> count.(n_passes: passes) end) == [1, 2, 3]
      assert count.(linetype: :dashed) == 2
      refute bare(pressed(%{pressure: :force}, linetype: :dashed)) =~ "dasharray"
    end

    # ggsketch counts a ribbon's alpha twice, 0.25 here.
    test "is as opaque under the pen as the line" do
      opacities = fn options ->
        ~r/<polygon[^>]*fill-opacity: ([\d.]+)/
        |> Regex.scan(bare(pressed(%{pressure: :force}, options)), capture: :all_but_first)
        |> List.flatten()
      end

      assert opacities.(alpha: 0.5) == ["0.50", "0.50"]
      assert opacities.([]) == []
    end

    test "keeps its arrow's heads" do
      drawn = bare(pressed(%{pressure: :force}, arrow: []))
      assert length(ribbons(drawn)) == 2
      assert drawn =~ "<polyline"
    end

    # Golden: ggsketch 2.0.0: each medium's ribbons are as wide as without a pressure times it, over
    # twelve seeds, and spray's dots are the same dots.
    test "multiplies its medium's own width, but spray's" do
      line = %Line{
        points: [{0.0, 0.0}, {144.0, 0.0}, {576.0, 0.0}],
        color: "#123456",
        opacity: 1.0,
        stroke_width: 4.0
      }

      draw = fn medium, pressure ->
        sketch = %Sketch{roughness: 0, bowing: 0, pressure: pressure}
        {shapes, _random} = Medium.draw(medium, line, line.points, sketch, Rough.random(1, 0))
        shapes
      end

      for medium <- Medium.names() -- [:spray] do
        tip = if medium in [:brush, :chalk, :marker, :highlighter], do: 0, else: @tip
        plain = Enum.flat_map(draw.(medium, :none), fn ribbon -> places(ribbon.points, tip) end)
        own = Enum.flat_map(draw.(medium, [1, 2, 0]), fn ribbon -> places(ribbon.points, tip) end)
        assert length(own) == length(plain)

        for {{{x, _y}, width}, {_middle, plain}} <- Enum.zip(own, plain) do
          pressure = if x <= 144, do: 1 + x / 144, else: 2 * (576 - x) / 432
          assert_in_delta width, plain * pressure, 1.0e-6
        end
      end

      assert draw.(:spray, [1, 2, 0]) == draw.(:spray, :none)
    end

    # Golden: ggsketch 2.0.0: a line whose rows are all in one place is the pen's dot, as wide as
    # the line, whatever it is pressed at.
    test "of no length is a dot of the line's width" do
      dot = %Segment{
        from: {10.0, 10.0},
        to: {10.0, 10.0},
        color: "#123456",
        opacity: 1.0,
        stroke_width: 4.0
      }

      sketch = %Sketch{roughness: 0, bowing: 0, passes: 1}

      draw = fn pressure ->
        Sketch.restyle(%{sketch | pressure: pressure}, [dot], {20.0, 20.0})
      end

      assert [%Circle{x: 10.0, y: 10.0, radius: 2.0}] = draw.(3)
    end

    test "below 0, or of no number, is refused, naming it" do
      below = Plot.scale_continuous_identity(pressed(%{pressure: :below}), :pressure)

      text =
        %{pressure: :name}
        |> pressed()
        |> Plot.scale_discrete_manual(:pressure, values: ["low", "low", "low", "low", "low"])

      for {plot, value} <- [{below, "-2"}, {text, ~s("low")}] do
        error = assert_raise ArgumentError, fn -> svg(plot) end
        assert Exception.message(error) =~ value
        assert Exception.message(error) =~ "pressure"
      end
    end
  end

  describe "the scale" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), layer_data() of a mapped 1 to 6 under each
    # scale, and of one value alone.
    test "runs from 0.2 to 1.6 unless given another range, and takes a scale's options" do
      rows = %{"x" => [1, 2, 3, 4, 5, 6], "y" => [1, 1, 1, 1, 1, 1]}
      plot = pressed(%{pressure: :x}, [], rows)
      scaled = fn options -> GigSketch.scale_pressure_continuous(plot, options) end
      even = [0.2, 0.48, 0.76, 1.04, 1.32, 1.6]
      within = 1.0e-6

      assert_close(pressures(plot), even, within)
      assert_close(pressures(pressed(%{pressure: :y}, [], rows)), List.duplicate(0.9, 6), within)
      assert_close(pressures(pressed(%{pressure: :day})), [0.2, 0.55, 0.9, 1.25, 1.6], within)
      assert_close(pressures(GigSketch.scale_pressure_continuous(plot)), even, within)
      assert_close(pressures(scaled.(range: {1, 3})), [1, 1.4, 1.8, 2.2, 2.6, 3], within)

      assert_close(
        pressures(scaled.(transform: :log10)),
        [0.2, 0.741594, 1.058406, 1.283188, 1.457542, 1.6],
        within
      )

      assert [nil, _, _, _, _, nil] = pressures(scaled.(limits: {2, 5}))

      assert_close(
        pressures(scaled.(limits: {2, 5}, na_value: 1)),
        [1, 0.2, 0.666667, 1.133333, 1.6, 1],
        within
      )
    end

    test "has none for text, but one by hand" do
      plot = pressed(%{pressure: :name})
      error = assert_raise ArgumentError, fn -> Giggly.layer_data(plot) end
      assert Exception.message(error) =~ "pressure"

      by_hand = Plot.scale_discrete_manual(plot, :pressure, values: [0.5, 1, 2, 1, 0.5])
      assert pressures(by_hand) == [0.5, 1, 2, 1, 0.5]
    end

    test "refuses a range that is no pair of numbers, 0 or more" do
      for range <- [{-1, 2}, {0, "b"}, [0, 1]] do
        error =
          assert_raise NimbleOptions.ValidationError, fn ->
            GigSketch.scale_pressure_continuous(pressed(%{}), range: range)
          end

        assert {error.key, error.value} == {:range, range}
      end
    end

    test "refuses what is no plot, and options that are no list" do
      for arguments <- [[%{}, []], [pressed(%{}), %{range: {0, 1}}]] do
        error =
          assert_raise FunctionClauseError, fn ->
            apply(GigSketch, :scale_pressure_continuous, arguments)
          end

        assert {error.module, error.function} == {GigSketch, :scale_pressure_continuous}
      end
    end

    test "refuses a palette, and names itself" do
      # The second refusal is Giggly's.
      for options <- [[palette: {:rescale, {0, 1}}], [labels: ["one"]]] do
        error =
          assert_raise ArgumentError, fn ->
            GigSketch.scale_pressure_continuous(pressed(%{}), options)
          end

        assert Exception.message(error) =~ "GigSketch.scale_pressure_continuous/2 "
      end
    end
  end

  describe "the legend" do
    # ggsketch draws none even with guide = "legend", unless the layer says show.legend = TRUE, and
    # then its keys are all alike. Here one asked for is drawn, each key at its own pressure.
    test "is drawn only where the scale asks for it, each key pressed as its value" do
      plot = pressed(%{pressure: :force}, n_passes: 1)
      keyed = GigSketch.scale_pressure_continuous(plot, range: {0.5, 2}, guide: :legend)

      refute svg(plot) =~ ">force</text>"
      assert svg(keyed) =~ ">force</text>"

      [_line | keys] = ribbons(svg(keyed))

      widths =
        Enum.map(keys, fn key ->
          {_middle, width} = hd(places(key))
          width / @line_width
        end)

      assert_close(widths, [0.5, 0.875, 1.25, 1.625, 2.0], 0.004)
    end
  end

  # Each level ribbon's widths at its first place and its last, in widths of the line.
  defp ends(ribbons) do
    Enum.flat_map(ribbons, fn ribbon ->
      widths = Enum.map(places(ribbon), fn {_middle, width} -> width / @line_width end)
      [hd(widths), List.last(widths)]
    end)
  end
end

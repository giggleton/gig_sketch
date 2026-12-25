defmodule GigSketch.SketchStyleTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot

  # The columns: `kind` six texts, `number` as many numbers, and `gap` a text and a missing one.
  @table %{
    "x" => [1, 2, 3, 4, 5, 6],
    "kind" => ["a", "b", "c", "d", "e", "f"],
    "number" => [0, 2, 4, 6, 8, 10],
    "gap" => ["a", nil, "a", "a", "a", "a"]
  }

  defp plot(aesthetic, column) do
    @table
    |> Plot.new(%{:x => :x, :y => :x, aesthetic => column})
    |> GigSketch.geom_sketch_tile()
  end

  defp drawn(plot, aesthetic) do
    plot
    |> Giggly.layer_data()
    |> DataFrame.pull(aesthetic)
  end

  # Each colour's red, green and blue.
  defp channels("#" <> digits) do
    for <<channel::binary-size(2) <- digits>>, do: String.to_integer(channel, 16)
  end

  describe "sketch_palette/1" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), sketch_palette().
    test "hands out the eight in order" do
      eight =
        ["#7BAFD4", "#C8553D", "#88B398", "#9B6FB0", "#E0A458", "#5C6B73", "#B05C7A", "#4E8C7D"]

      assert GigSketch.sketch_palette() == eight
      for count <- 0..8, do: assert(GigSketch.sketch_palette(count) == Enum.take(eight, count))
    end

    # Golden: as above, sketch_palette(9) and sketch_palette(10), which R rounds down.
    test "blends more than eight through them" do
      for blended <- [
            ~w(#7AAED3 #C4624F #A19E80 #9689A7 #C28886 #B08E64 #736874 #A6647A #4D8C7D),
            ~w(#7AAED3 #C16B5D #AF8D6E #919DA0 #A474A7 #D99D63 #8B7D6B #846676 #9F697A #4D8C7D)
          ] do
        colors = GigSketch.sketch_palette(length(blended))
        assert length(colors) == length(blended)

        for {color, golden} <- Enum.zip(colors, blended),
            {channel, expected} <- Enum.zip(channels(color), channels(golden)),
            do: assert_in_delta(channel, expected, 1)
      end
    end

    test "refuses a count that is no whole number, or below 0, at the call" do
      for count <- [-1, 2.5, "three"] do
        error = assert_raise FunctionClauseError, fn -> GigSketch.sketch_palette(count) end
        assert {error.module, error.function} == {GigSketch, :sketch_palette}
      end
    end
  end

  describe "the discrete scales" do
    test "give each value its colour, their options kept" do
      colors = GigSketch.sketch_palette(6)

      for {scale, aesthetic} <- [
            {&GigSketch.scale_color_sketch/2, :color},
            {&GigSketch.scale_fill_sketch/2, :fill}
          ] do
        assert aesthetic |> plot(:kind) |> scale.([]) |> drawn(aesthetic) == colors

        assert aesthetic |> plot(:kind) |> scale.(name: "Sort") |> Giggly.to_svg() |> to_text() =~
                 ">Sort</text>"
      end
    end

    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), scale_colour_sketch()'s na.value, NA.
    test "leave a missing value undrawn unless na_value: colours it" do
      for {scale, aesthetic} <- [
            {&GigSketch.scale_color_sketch/2, :color},
            {&GigSketch.scale_fill_sketch/2, :fill}
          ] do
        missing = fn options ->
          aesthetic |> plot(:gap) |> scale.(options) |> drawn(aesthetic) |> Enum.at(1)
        end

        assert missing.([]) == nil
        assert missing.(na_value: "red") == "#FF0000"
      end
    end

    test "refuse a ninth value when the plot is run" do
      nine = %{"x" => Enum.to_list(1..9), "kind" => Enum.map(1..9, &Integer.to_string/1)}

      plot =
        nine
        |> Plot.new(%{x: :x, y: :x, fill: :kind})
        |> GigSketch.geom_sketch_tile()
        |> GigSketch.scale_fill_sketch()

      error = assert_raise ArgumentError, fn -> Giggly.layer_data(plot) end
      assert error.message =~ "9"
      assert error.message =~ "8"
    end
  end

  describe "the continuous scales" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), scale_colour_sketch_c()'s palette at 0, 0.25,
    # 0.5, 0.75 and 1, and its na.value, grey50.
    test "run from a near white through a pale blue to a dark one" do
      table = %{"x" => [0, 1, 2, 3, 4], "gap" => [0, nil, 2, 3, 4]}

      for {scale, aesthetic} <- [
            {&GigSketch.scale_color_sketch_c/2, :color},
            {&GigSketch.scale_fill_sketch_c/2, :fill}
          ] do
        colors = fn column, options ->
          table
          |> Plot.new(%{:x => :x, :y => :x, aesthetic => column})
          |> GigSketch.geom_sketch_tile()
          |> scale.(options)
          |> drawn(aesthetic)
        end

        assert colors.(:x, []) == ["#EAF3FA", "#B4D0E7", "#7BAFD4", "#567F9E", "#34536B"]
        assert Enum.at(colors.(:gap, []), 1) == "#7F7F7F"
        assert Enum.at(colors.(:x, limits: {0, 8}), 4) == "#7BAFD4"
      end
    end
  end

  describe "every scale" do
    test "refuses colours of the caller's, naming itself and them" do
      for {function, option} <- [
            scale_color_sketch: :palette,
            scale_fill_sketch: :palette,
            scale_color_sketch_c: :colors,
            scale_fill_sketch_c: :colors
          ] do
        error =
          assert_raise ArgumentError, fn ->
            apply(GigSketch, function, [plot(:fill, :kind), [{option, ["red", "blue"]}]])
          end

        assert error.message =~ "GigSketch.#{function}/2"
        assert error.message =~ "#{option}:"
        assert error.message =~ ~s(["red", "blue"])
      end
    end

    test "refuses a plot that is none and options that are no list, at the call" do
      for function <- [
            :scale_color_sketch,
            :scale_fill_sketch,
            :scale_color_sketch_c,
            :scale_fill_sketch_c
          ],
          arguments <- [[%{}, []], [plot(:fill, :kind), %{}]] do
        error = assert_raise FunctionClauseError, fn -> apply(GigSketch, function, arguments) end
        assert {error.module, error.function} == {GigSketch, function}
      end
    end
  end

  describe "sketch_style/3" do
    # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), sketch_style()'s paper, geom ink and
    # palettes, look6/b.txt.
    @styles [
      notebook: {:notebook, "#2B2B2B", ~w(#1D3F8F #2B2B2B #C0392B #1E7D32 #6A3D9A #B15928)},
      chalkboard: {:chalkboard, "#F5F5EF", ~w(#F5F5EF #FFD166 #A8DADC #F4A3B5 #B8E0A0 #E0C3FC)},
      blueprint: {:blueprint, "#EEF4F8", ~w(#EEF4F8 #9FD0E8 #FFD166 #F4A3B5 #B8E0A0)},
      field_notes: {:kraft, "#4A3728", ~w(#4A3728 #8C3B2E #4D5D43 #7A5C3D #3F5566 #9C7A2F)},
      graphite: {:none, "#3A3A3A", ~w(#3A3A3A #6F6F6F #545454 #8F8F8F #262626)}
    ]

    test "draws on its paper, its marks in its ink and its groups in its colours" do
      for {style, {paper, ink, palette}} <- @styles, aesthetic <- [:color, :fill] do
        table = %{
          "x" => Enum.to_list(1..length(palette)),
          "kind" => Enum.take(@table["kind"], length(palette))
        }

        plot =
          table
          |> Plot.new(%{:x => :x, :y => :x, aesthetic => :kind})
          |> GigSketch.geom_sketch_tile()
          |> GigSketch.geom_sketch_line(%{x: :x, y: :x}, inherit_aes: false)
          |> GigSketch.sketch_style(style)

        assert drawn(plot, aesthetic) == palette
        assert plot |> Giggly.layer_data(1) |> DataFrame.pull(:color) |> Enum.uniq() == [ink]

        papered = GigSketch.theme_sketch(plot, paper: paper).theme.settings
        ours = plot.theme.settings
        assert Map.drop(ours, [:geom, :palette_color_discrete]) == Map.delete(papered, :geom)
        assert ours[:geom][:paper] == papered[:geom][:paper]
      end
    end

    test "takes the theme's options, and is the theme it returns without a plot" do
      options = [rough_frame: true, base_size: 14, seed: 3]
      plot = plot(:fill, :kind)
      styled = GigSketch.sketch_style(plot, :notebook, options)
      sketched = GigSketch.theme_sketch(plot, [{:paper, :notebook} | options])

      assert Map.drop(styled.theme.settings, [:geom, :palette_color_discrete]) ==
               sketched.theme.settings

      assert Plot.theme(plot, GigSketch.sketch_style(:notebook, options)) == styled

      assert Plot.theme(plot, GigSketch.sketch_style(:graphite)) ==
               GigSketch.sketch_style(plot, :graphite)
    end

    test "leaves numbers their gradient and a missing value grey, and gives way to a scale before or after it" do
      numbered = plot(:fill, :number)
      assert drawn(GigSketch.sketch_style(numbered, :notebook), :fill) == drawn(numbered, :fill)

      missing = plot(:fill, :gap)

      assert missing |> GigSketch.sketch_style(:notebook) |> drawn(:fill) |> Enum.at(1) ==
               "#7F7F7F"

      grouped = plot(:fill, :kind)
      own = GigSketch.sketch_palette(6)

      for plot <- [
            grouped |> GigSketch.scale_fill_sketch() |> GigSketch.sketch_style(:notebook),
            grouped |> GigSketch.sketch_style(:notebook) |> GigSketch.scale_fill_sketch()
          ],
          do: assert(drawn(plot, :fill) == own)
    end

    test "refuses more groups than it has colours when the plot is run" do
      plot = GigSketch.sketch_style(plot(:fill, :kind), :blueprint)
      error = assert_raise ArgumentError, fn -> Giggly.layer_data(plot) end
      assert error.message =~ "6"
      assert error.message =~ "5"
    end

    test "refuses a style it does not have, naming it and those it has" do
      error = assert_raise ArgumentError, fn -> GigSketch.sketch_style(:parchment) end
      assert error.message =~ ":parchment"
      assert error.message =~ "[:notebook, :chalkboard, :blueprint, :field_notes, :graphite]"
    end

    test "refuses a paper of the caller's and an option it does not know" do
      for option <- [:paper, :rough] do
        assert_raise NimbleOptions.ValidationError,
                     ~r/unknown options \[#{inspect(option)}\]/,
                     fn ->
                       GigSketch.sketch_style(:notebook, [{option, :graph}])
                     end
      end
    end

    test "refuses a style that is no atom and options that are no list, at the call" do
      plot = plot(:fill, :kind)

      for arguments <- [
            ["notebook"],
            [plot],
            [plot, "notebook"],
            [plot, :notebook, %{}],
            [:notebook, %{}],
            [:notebook, [], [seed: 2]]
          ] do
        error =
          assert_raise FunctionClauseError, fn -> apply(GigSketch, :sketch_style, arguments) end

        assert {error.module, error.function} == {GigSketch, :sketch_style}
      end
    end
  end

  defp to_text(svg), do: IO.iodata_to_binary(svg)
end

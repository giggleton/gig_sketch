defmodule GigSketch.AnnotateTest do
  use ExUnit.Case, async: true

  alias Giggly.DataFrame
  alias Giggly.Plot

  @rows %{"x" => [1, 2, 3], "y" => [3, 5, 2]}

  defp plot, do: Plot.new(@rows, %{x: :x, y: :y})

  defp svg(plot) do
    plot
    |> Giggly.to_svg()
    |> IO.iodata_to_binary()
  end

  # ggsketch 2.0.0's `annotate_sketch()` takes "point", "line", "path", "segment", "rect",
  # "polygon", "circle" and "ellipse", each its geom_sketch_* layer of the values given,
  # `inherit.aes = FALSE`, `show.legend = FALSE`.
  describe "annotate_sketch/3" do
    test "each name is Giggly's annotation drawn by its sketched geom, naming the function" do
      for {name, module, options} <- [
            {:point, GigSketch.SketchPoint, [x: [2, 3], y: 4, colour: ["red", "blue"], seed: 7]},
            {:line, GigSketch.SketchLine, [x: [1, 3], y: [2, 4], roughness: 2]},
            {:path, GigSketch.SketchPath, [x: [1, 3, 2], y: [2, 4, 5], linewidth: [1, 2, 3]]},
            {:segment, GigSketch.SketchSegment, [x: 1, y: 2, xend: 3, yend: 4, n_passes: 1]},
            {:rect, GigSketch.SketchRect,
             [xmin: 1, xmax: 2, ymin: 3, ymax: 4, fill_style: :dots, fill: ["gold"]]},
            {:polygon, GigSketch.SketchPolygon, [x: [1, 2, 3], y: [2, 4, 2], alpha: 0.5]},
            {:circle, GigSketch.SketchCircle, [x: [1, 3], y: 2, r: [0.5, 1], fill: "gold"]},
            {:ellipse, GigSketch.SketchEllipse, [x: 2, y: 3, a: 1, b: 0.5, hachure_angle: 30]}
          ] do
        annotated = GigSketch.annotate_sketch(plot(), name, options)

        assert {name, annotated} ==
                 {name,
                  Plot.annotate(
                    plot(),
                    module,
                    [function: "GigSketch.annotate_sketch/3"] ++ options
                  )}
      end
    end

    test "each look is one value or one per annotation, the hand's options one value" do
      plot =
        GigSketch.annotate_sketch(plot(), :point,
          x: [2, 3],
          y: 4,
          colour: ["red", "blue"],
          roughness: 2
        )

      assert DataFrame.pull(Giggly.layer_data(plot), :color) == ["#FF0000", "#0000FF"]

      drawn = svg(plot)
      assert drawn =~ "#FF0000"
      assert drawn =~ "#0000FF"

      several =
        assert_raise NimbleOptions.ValidationError, fn ->
          GigSketch.annotate_sketch(plot(), :point, x: 1, y: 1, roughness: [1, 2])
        end

      assert several.key == :roughness
    end

    test "a name it does not draw with is refused, naming those it does" do
      error =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch(plot(), :text, x: 1, y: 1)
        end

      assert error.message ==
               "GigSketch.annotate_sketch/3 draws with :point, :line, :path, :segment, :rect, " <>
                 ":polygon, :circle, :ellipse, :arrow, :callout, :bracket, got: :text"
    end

    test "its refusals name it" do
      needed =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch(plot(), :segment, x: 1, y: 1)
        end

      assert String.starts_with?(
               needed.message,
               "GigSketch.annotate_sketch/3 needs one of :xend, :yend"
             )

      unequal =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch(plot(), :point, x: [1, 2], y: [1, 2, 3])
        end

      assert String.starts_with?(unequal.message, "GigSketch.annotate_sketch/3 gives :x 2 values")
    end
  end

  # ggsketch's `annotate_sketch_underline()`: a segment layer per stroke from x to xend at y,
  # `n_passes = 1`, grey15 at 0.7 mm, roughness 1.6, bowing 0.4, the strokes seeded 17 apart, as
  # `ggplot_build()` shows seeds 18 and 35 from its default seed.
  describe "annotate_sketch_underline/2" do
    test "draws an annotation of segments per stroke, each once and seeded 17 past the last" do
      stroke = fn plot, seed ->
        Plot.annotate(plot, GigSketch.SketchSegment,
          function: "GigSketch.annotate_sketch_underline/2",
          n_passes: 1,
          seed: seed,
          x: [1, 2],
          xend: 3,
          y: [4, 5],
          colour: "#262626",
          linewidth: 0.7,
          roughness: 1.6,
          bowing: 0.4,
          yend: [4, 5]
        )
      end

      plot =
        GigSketch.annotate_sketch_underline(plot(), x: [1, 2], xend: 3, y: [4, 5], strokes: 2)

      assert svg(plot) ==
               plot()
               |> stroke.(18)
               |> stroke.(35)
               |> svg()

      frame = Giggly.layer_data(plot, 0)

      assert {DataFrame.pull(frame, :y), DataFrame.pull(frame, :yend),
              DataFrame.pull(frame, :xend)} ==
               {[4.0, 5.0], [4.0, 5.0], [3.0, 3.0]}
    end

    test "one stroke unless given, its looks and hand as given, colour spelt either way" do
      given = [x: 1, xend: 2, y: 3, linewidth: 1.2, roughness: 0.5, bowing: 2, seed: 5]

      for {spelling, colour} <- [color: "red", colour: "blue"] do
        underlined = GigSketch.annotate_sketch_underline(plot(), [{spelling, colour} | given])

        assert svg(underlined) ==
                 Plot.annotate(
                   plot(),
                   GigSketch.SketchSegment,
                   [
                     function: "GigSketch.annotate_sketch_underline/2",
                     n_passes: 1,
                     seed: 22,
                     x: 1,
                     xend: 2,
                     y: 3,
                     linewidth: 1.2,
                     roughness: 0.5,
                     bowing: 2,
                     yend: 3
                   ] ++ [{spelling, colour}]
                 )
                 |> svg()
      end
    end

    test "an end height, a number of passes, too few strokes or no xend are refused" do
      for {option, reason} <- [
            {[yend: 1], "draws each underline along its y, so it takes no yend:"},
            {[n_passes: 2], "draws each stroke once, so it takes no n_passes:"}
          ] do
        error =
          assert_raise ArgumentError, fn ->
            GigSketch.annotate_sketch_underline(plot(), [x: 1, xend: 2, y: 3] ++ option)
          end

        assert error.message == "GigSketch.annotate_sketch_underline/2 " <> reason
      end

      for {option, key} <- [{[strokes: 0], :strokes}, {[seed: 1.5], :seed}] do
        error =
          assert_raise NimbleOptions.ValidationError, fn ->
            GigSketch.annotate_sketch_underline(plot(), [x: 1, xend: 2, y: 3] ++ option)
          end

        assert error.key == key
      end

      missing =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch_underline(plot(), x: 1, y: 3)
        end

      assert missing.message ==
               "GigSketch.annotate_sketch_underline/2 needs xend:, where each underline ends"

      # With no height, no end is put, so the segments' own need is what refuses it.
      unplaced =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch_underline(plot(), x: 1, xend: 3)
        end

      assert String.starts_with?(
               unplaced.message,
               "GigSketch.annotate_sketch_underline/2 needs :y"
             )
    end
  end

  # ggsketch 2.0.0's `annotate_sketch_highlight()` (ggplot2 4.0.3, R 4.6.1), hl.R: a segment layer in
  # the "highlighter", #f7e017 at 8 mm unless given.
  describe "annotate_sketch_highlight/2" do
    test "draws an annotation of segments in the highlighter, yellow and 8 mm" do
      places = [x: [1, 2], xend: 3, y: [4, 5], yend: [5, 5]]

      assert GigSketch.annotate_sketch_highlight(plot(), places) ==
               Plot.annotate(
                 plot(),
                 GigSketch.SketchSegment,
                 [
                   function: "GigSketch.annotate_sketch_highlight/2",
                   medium: :highlighter,
                   linewidth: 8,
                   colour: "#F7E017"
                 ] ++ places
               )
    end

    # Golden: one ribbon a highlight, 4.2 times 8 mm wide, 71.7 points, 0.1225 opaque; level where no
    # yend: is given.
    test "is a level ribbon where given no yend:" do
      drawn =
        plot()
        |> GigSketch.annotate_sketch_highlight(x: 1, xend: 3, y: 4, roughness: 0)
        |> svg()

      assert [[_polygon, points]] =
               Regex.scan(
                 ~r/<polygon points='([^']+)'[^>]*fill: #F7E017; fill-opacity: 0.12/,
                 drawn
               )

      heights =
        for point <- String.split(points) do
          [_x, y] = String.split(point, ",")
          String.to_float(y)
        end

      assert_in_delta Enum.max(heights) - Enum.min(heights), 71.7, 2.2
    end

    test "takes a segment's looks and the hand's options, colour spelt either way" do
      given = [x: 1, xend: 2, y: 3, linewidth: 3, alpha: 0.5, bowing: 2, seed: 5]

      for {spelling, colour} <- [color: "red", colour: "blue"] do
        options = [{spelling, colour} | given]

        assert plot() |> GigSketch.annotate_sketch_highlight(options) |> svg() ==
                 plot()
                 |> GigSketch.annotate_sketch(:segment, [medium: :highlighter] ++ options)
                 |> svg()
      end
    end

    test "a medium, or neither end, is refused by its name" do
      medium =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch_highlight(plot(), x: 1, xend: 2, y: 3, medium: :marker)
        end

      assert medium.message ==
               "GigSketch.annotate_sketch_highlight/2 draws in the highlighter, so it takes no medium:"

      endless =
        assert_raise ArgumentError, fn ->
          GigSketch.annotate_sketch_highlight(plot(), x: 1, y: 3)
        end

      assert String.starts_with?(
               endless.message,
               "GigSketch.annotate_sketch_highlight/2 needs one of :xend, :yend"
             )
    end
  end
end

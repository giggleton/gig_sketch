defmodule GigSketch.SketchHighlight do
  @moduledoc false

  # ggsketch's `annotate_sketch_highlight()`, as running it shows it: an annotation of sketched
  # segments (`GigSketch.SketchSegment`) in the highlighter, `#f7e017` at 8 mm unless given. Every
  # other option but `medium:`, which it refuses as R does, is handed to the segments, as R hands
  # its `...`.

  alias Giggly.Plot

  @function "GigSketch.annotate_sketch_highlight/2"
  @yellow "#F7E017"
  @linewidth 8

  @doc false
  @spec options() :: keyword()
  def options do
    [
      colour: [
        type: :any,
        default: @yellow,
        doc: "The highlighter's colour, a yellow unless given, `color:` too."
      ],
      linewidth: [
        type: :any,
        default: @linewidth,
        doc: "The line's width in millimetres, which the highlighter draws 4.2 times as wide."
      ]
    ]
  end

  @doc false
  @spec annotate(Plot.t(), keyword()) :: Plot.t()
  def annotate(%Plot{} = plot, options) do
    if Keyword.has_key?(options, :medium),
      do: raise(ArgumentError, "#{@function} draws in the highlighter, so it takes no medium:")

    options = options |> put_colour() |> Keyword.put_new(:linewidth, @linewidth)

    Plot.annotate(
      plot,
      GigSketch.SketchSegment,
      [function: @function, medium: :highlighter] ++ options
    )
  end

  # The yellow unless a colour is given, by either spelling.
  defp put_colour(options) do
    if Keyword.has_key?(options, :colour) or Keyword.has_key?(options, :color),
      do: options,
      else: Keyword.put(options, :colour, @yellow)
  end
end

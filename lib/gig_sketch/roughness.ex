defmodule GigSketch.Roughness do
  @moduledoc false

  # `roughness` as an aesthetic: each mark drawn as rough as its row says, on the layers ggsketch
  # 2.0.0 takes it for, bars, rectangles, tiles, points, segments, spokes, circles and ellipses
  # (`maps: [:roughness]` in `GigSketch.SketchGeom`, and every `GigSketch.SketchOval`).
  #
  # Their rows hold a `roughness` column: the mapped one, scaled, or the layer's own roughness in
  # every row, so a layer that maps none is drawn as one of one roughness. A layer given
  # `roughness:` draws every mark so, whatever is mapped, as a look set for a layer is every
  # mark's, in ggplot2 and Giggly alike: its layer function unmaps it.
  #
  # A mark whose roughness is missing or is no number of 0 or more is refused: ggsketch fails on a
  # missing one or a text one with an error of R's own, and draws one below 0, which its layers'
  # own `roughness:` does not allow here.

  alias GigSketch.{Sketch, SketchGeom}

  # ggsketch's `scale_roughness_continuous(range = c(0.01, 0.75))`.
  @range {0.01, 0.75}

  @doc false
  @spec scale_schema() :: keyword()
  def scale_schema do
    [
      range: [
        type: {:custom, SketchGeom, :validate_range, []},
        default: @range,
        doc: "The roughness of the lowest value and of the highest, each 0 or more."
      ]
    ]
  end

  # `Giggly.Plot.continuous_scale/3`'s options for a scale of roughness, from those a call of
  # `function` gives (`GigSketch.SketchGeom.range_scale/4`).
  @doc false
  @spec scale(keyword(), String.t()) :: keyword()
  def scale(options, function),
    do: SketchGeom.range_scale(options, function, scale_schema(), "how rough its marks are")

  # The scale a mapped roughness takes unless the plot gives it one.
  @doc false
  @spec default_scales() :: %{roughness: keyword()}
  def default_scales, do: %{roughness: [continuous: [palette: {:rescale, @range}, guide: :none]]}

  # The sketch as rough as a row or a legend's key says.
  @doc false
  @spec roughen(Sketch.t(), term()) :: Sketch.t()
  def roughen(sketch, roughness) do
    case SketchGeom.validate_non_negative(roughness) do
      {:ok, roughness} ->
        %{sketch | roughness: roughness}

      {:error, _reason} ->
        raise ArgumentError,
              "each mark's roughness is a number, 0 or more, but one's is #{inspect(roughness)}" <>
                hint(roughness)
    end
  end

  defp hint(nil) do
    ", its value missing or outside its scale's limits; give the scale na_value:, the roughness " <>
      "such a mark is drawn with, as GigSketch.scale_roughness_continuous/2 takes it"
  end

  defp hint(_roughness), do: ""
end

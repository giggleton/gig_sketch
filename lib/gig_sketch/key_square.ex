defmodule GigSketch.KeySquare do
  @moduledoc false

  # A sketched callout's legend key: a square drawn by hand from 0.12 to 0.88 of the key's width
  # and height, filled in the key's fill as its sketch fills, outlined solid in its colour, both
  # at its alpha, as ggsketch 2.0.0 draws its callouts' keys, worked out in points once the key's
  # size is known.

  alias Giggly.Drawing.Rectangle
  alias GigSketch.Sketch

  @enforce_keys [:fill, :fill_opacity, :color, :color_opacity, :stroke_width, :sketch]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          fill: String.t() | :none,
          fill_opacity: float(),
          color: String.t() | :none,
          color_opacity: float(),
          stroke_width: float(),
          sketch: Sketch.t()
        }

  @near 0.12
  @far 0.88

  defimpl Giggly.Drawing do
    def draw(key, size), do: GigSketch.KeySquare.draw(key, size)
  end

  @doc false
  @spec draw(t(), {float(), float()}) :: [Giggly.Drawing.t()]
  def draw(%__MODULE__{} = key, {width, height} = size) do
    square = %Rectangle{
      xmin: @near * width,
      xmax: @far * width,
      ymin: @near * height,
      ymax: @far * height,
      fill: key.fill,
      fill_opacity: key.fill_opacity,
      color: key.color,
      color_opacity: key.color_opacity,
      stroke_width: key.stroke_width
    }

    Sketch.restyle(key.sketch, [square], size)
  end
end

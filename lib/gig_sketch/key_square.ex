defmodule GigSketch.KeySquare do
  @moduledoc false

  # A sketched callout's or group mark's legend key: a square drawn by hand from 0.12 to 0.88 of
  # the key's width and height, filled in the key's fill as its sketch fills, outlined in its
  # colour, both at its alpha, as ggsketch 2.0.0 draws their keys, worked out in points once the
  # key's size is known. A mark's outline is in the key's line type (`dashes`), a callout's solid.

  alias Giggly.Drawing.Rectangle
  alias GigSketch.Sketch

  @enforce_keys [:fill, :fill_opacity, :color, :color_opacity, :stroke_width, :sketch]
  defstruct @enforce_keys ++ [dashes: :none]

  @type t :: %__MODULE__{
          fill: String.t() | :none,
          fill_opacity: float(),
          color: String.t() | :none,
          color_opacity: float(),
          stroke_width: float(),
          dashes: Giggly.Drawing.dashes(),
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
    {color, color_opacity} = outline(key)

    square = %Rectangle{
      xmin: @near * width,
      xmax: @far * width,
      ymin: @near * height,
      ymax: @far * height,
      fill: key.fill,
      fill_opacity: key.fill_opacity,
      color: color,
      color_opacity: color_opacity,
      stroke_width: key.stroke_width,
      dashes: key.dashes
    }

    Sketch.restyle(key.sketch, [square], size)
  end

  # A blank line draws no outline.
  defp outline(%{dashes: :blank}), do: {:none, 0.0}
  defp outline(key), do: {key.color, key.color_opacity}
end

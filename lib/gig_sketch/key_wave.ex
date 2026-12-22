defmodule GigSketch.KeyWave do
  @moduledoc false

  # A sketched arrow's legend key: a wavy line drawn by hand across the key, through a tenth,
  # four tenths, six tenths and nine tenths of its width, at half its height and a twentieth above
  # and below, as ggsketch 2.0.0 draws its arrows' keys, in the key's colour, opacity, width and
  # line type, worked out in points once the key's size is known.

  alias Giggly.Drawing.Line
  alias GigSketch.Sketch

  @enforce_keys [:color, :opacity, :stroke_width, :dashes, :sketch]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          color: String.t() | :none,
          opacity: float(),
          stroke_width: float(),
          dashes: Giggly.Drawing.dashes(),
          sketch: Sketch.t()
        }

  @places [{0.1, 0.5}, {0.4, 0.55}, {0.6, 0.45}, {0.9, 0.5}]

  defimpl Giggly.Drawing do
    def draw(key, size), do: GigSketch.KeyWave.draw(key, size)
  end

  @doc false
  @spec draw(t(), {float(), float()}) :: [Giggly.Drawing.t()]
  def draw(%__MODULE__{dashes: :blank}, _size), do: []

  def draw(%__MODULE__{} = key, {width, height} = size) do
    line = %Line{
      points: Enum.map(@places, fn {x, y} -> {x * width, y * height} end),
      color: key.color,
      opacity: key.opacity,
      stroke_width: key.stroke_width,
      dashes: key.dashes
    }

    Sketch.restyle(key.sketch, [line], size)
  end
end

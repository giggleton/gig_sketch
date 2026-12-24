defmodule GigSketch.LabelBox do
  @moduledoc false

  # The style a repelled label's box is drawn in: the box as Giggly's label draws it, a polygon
  # with square corners, turned or not, its corners rounded by `corner_radius` (`GigSketch.Corners`)
  # and then drawn by hand by `sketch`. Giggly's own rounding is a circle's, a length on every side,
  # where ggsketch's follows each side, so it is done here, along the box's sides as they lie.

  alias Giggly.Drawing.Polygon
  alias GigSketch.{Corners, Sketch}

  @enforce_keys [:sketch, :corner_radius]
  defstruct @enforce_keys

  @type t :: %__MODULE__{sketch: Sketch.t(), corner_radius: number()}

  defimpl Giggly.Drawing.Style do
    def restyle(box, shapes, size), do: GigSketch.LabelBox.restyle(box, shapes, size)
  end

  # Handed a label's box alone: its text has no shape, so no style is handed it.
  @doc false
  @spec restyle(t(), [Polygon.t()], {float(), float()}) :: [Giggly.Drawing.t()]
  def restyle(%__MODULE__{} = box, [%Polygon{points: points} = outline], size) do
    corners = Corners.distinct(points)
    rounded = %{outline | points: Corners.rounded(corners, box.corner_radius)}
    Sketch.restyle(box.sketch, [rounded], size)
  end
end

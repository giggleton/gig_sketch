defmodule GigSketch.Rings do
  @moduledoc false

  # A panel's marks round its groups (`GigSketch.SketchMark`), each a ring of places in the panel's
  # units and the look it is drawn in, turned to points once the panel's size is known and drawn by
  # the sketch as polygons, straight from place to place, as ggsketch draws its marks.

  alias Giggly.Drawing.Polygon
  alias GigSketch.Sketch

  @enforce_keys [:rings, :sketch]
  defstruct @enforce_keys

  # A mark's places, its fill and its colour each as a hex and an opacity, and its line.
  @type ring :: %{
          places: [{number(), number()}],
          fill: {String.t() | :none, float()},
          outline: {String.t() | :none, float()},
          stroke_width: float(),
          dashes: Giggly.Drawing.dashes()
        }

  @type t :: %__MODULE__{rings: [ring()], sketch: Sketch.t()}

  defimpl Giggly.Drawing do
    def draw(drawing, {width, height} = size) do
      shapes =
        Enum.map(drawing.rings, fn ring ->
          {fill, fill_opacity} = ring.fill
          {color, color_opacity} = outline(ring)

          %Polygon{
            points: Enum.map(ring.places, fn {x, y} -> {x * width, y * height} end),
            fill: fill,
            fill_opacity: fill_opacity,
            color: color,
            color_opacity: color_opacity,
            stroke_width: ring.stroke_width,
            dashes: ring.dashes
          }
        end)

      Sketch.restyle(drawing.sketch, shapes, size)
    end

    # A blank line draws no outline.
    defp outline(%{dashes: :blank}), do: {:none, 0.0}
    defp outline(ring), do: ring.outline
  end
end

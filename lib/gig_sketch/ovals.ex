defmodule GigSketch.Ovals do
  @moduledoc false

  # A panel's ovals, each its middle and radii in the panel's units and its outline's and fill's
  # colour and opacity, worked out in points once the panel's size is known and drawn by the
  # sketch, each with both radii above 0, as ggsketch draws only those.

  alias GigSketch.{Oval, Sketch}

  @enforce_keys [:ovals, :stroke_width, :dashes, :sketch]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          ovals: [map()],
          stroke_width: float(),
          dashes: Giggly.Drawing.dashes(),
          sketch: Sketch.t()
        }

  defimpl Giggly.Drawing do
    def draw(drawing, {width, height} = size) do
      shapes =
        drawing.ovals
        |> Enum.map(fn %{middle: {x, y}, radii: {across, up}} = oval ->
          {color, color_opacity} = outline(oval.outline, drawing.dashes)
          {fill, fill_opacity} = oval.fill

          %Oval{
            x: x * width,
            y: y * height,
            radius_x: across * width,
            radius_y: up * height,
            fill: fill,
            fill_opacity: fill_opacity,
            color: color,
            color_opacity: color_opacity,
            stroke_width: drawing.stroke_width,
            dashes: dashes(drawing.dashes)
          }
        end)
        |> Enum.filter(fn oval -> oval.radius_x > 0 and oval.radius_y > 0 end)

      Sketch.restyle(drawing.sketch, shapes, size)
    end

    # A blank line draws no outline.
    defp outline(_outline, :blank), do: {:none, 0.0}
    defp outline(outline, _dashes), do: outline

    defp dashes(:blank), do: :none
    defp dashes(dashes), do: dashes
  end
end

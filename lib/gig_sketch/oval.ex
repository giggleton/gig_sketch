defmodule GigSketch.Oval do
  @moduledoc false

  # An ellipse round `x` and `y`, `radius_x` points across and `radius_y` up, in points from its
  # box's bottom left, y up, filled and outlined as `Giggly.Drawing.Circle` is: the shape a
  # sketched circle or ellipse (`GigSketch.SketchOval`) hands the sketch (`GigSketch.Sketch`),
  # which draws it by hand. Giggly draws no such shape, so it is gig_sketch's own, never handed to
  # Giggly.

  @enforce_keys [:x, :y, :radius_x, :radius_y]
  defstruct [
    :x,
    :y,
    :radius_x,
    :radius_y,
    fill: :none,
    fill_opacity: 1.0,
    color: "#000000",
    color_opacity: 1.0,
    stroke_width: 0.75,
    dashes: :none,
    line_end: :round,
    line_join: :round,
    mitre_limit: 10.0
  ]

  @type t :: %__MODULE__{
          x: float(),
          y: float(),
          radius_x: float(),
          radius_y: float(),
          fill: String.t() | :none,
          fill_opacity: float(),
          color: String.t() | :none,
          color_opacity: float(),
          stroke_width: float(),
          dashes: Giggly.Drawing.dashes(),
          line_end: Giggly.Drawing.line_end(),
          line_join: Giggly.Drawing.line_join(),
          mitre_limit: float()
        }
end

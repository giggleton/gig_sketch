defmodule GigSketch.SketchArea do
  @moduledoc false

  # Sketched areas: `Giggly.Geom.Area`'s, drawn by hand, grey60 with no outline, as ggsketch's
  # are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Area,
    kind: :filled,
    roughness: 1,
    looks: [color: :none, fill: {:mix, 0.6}, linewidth: 0.5]
end

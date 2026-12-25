defmodule GigSketch.SketchSmooth do
  @moduledoc false

  # Sketched smooths: `Giggly.Geom.Smooth`'s, drawn by hand in the theme's accent, blue by default, round a grey60
  # band (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Smooth,
    kind: :filled,
    roughness: 1,
    looks: [color: :accent, fill: {:mix, 0.6}, linewidth: 1, alpha: 0.4]
end

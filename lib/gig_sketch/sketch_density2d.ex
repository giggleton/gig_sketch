defmodule GigSketch.SketchDensity2d do
  @moduledoc false

  # Sketched 2D density contours: `Giggly.Geom.Density2d`'s, drawn by hand
  # (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Density2d,
    kind: :stroked,
    roughness: 0.7,
    bowing: 0.5,
    maps: [:pressure],
    media: true
end

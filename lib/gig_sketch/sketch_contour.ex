defmodule GigSketch.SketchContour do
  @moduledoc false

  # Sketched contours: `Giggly.Geom.Contour`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Contour,
    kind: :stroked,
    roughness: 0.7,
    bowing: 0.5,
    maps: [:pressure],
    media: true
end

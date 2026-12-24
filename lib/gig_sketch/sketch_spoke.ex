defmodule GigSketch.SketchSpoke do
  @moduledoc false

  # Sketched spokes: `Giggly.Geom.Spoke`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Spoke,
    kind: :stroked,
    roughness: 1,
    media: true,
    maps: [:roughness]
end

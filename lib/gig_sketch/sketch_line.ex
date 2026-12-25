defmodule GigSketch.SketchLine do
  @moduledoc false

  # Sketched lines: `Giggly.Geom.Line`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Line,
    kind: :stroked,
    roughness: 1,
    maps: [:pressure],
    media: true
end

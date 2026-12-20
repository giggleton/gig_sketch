defmodule GigSketch.SketchHline do
  @moduledoc false

  # Sketched level reference lines: `Giggly.Geom.Hline`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Hline,
    kind: :stroked,
    roughness: 0.6,
    bowing: 0.5
end

defmodule GigSketch.SketchVline do
  @moduledoc false

  # Sketched upright reference lines: `Giggly.Geom.Vline`'s, drawn by hand
  # (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Vline,
    kind: :stroked,
    roughness: 0.6,
    bowing: 0.5
end

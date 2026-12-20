defmodule GigSketch.SketchAbline do
  @moduledoc false

  # Sketched sloped reference lines: `Giggly.Geom.Abline`'s, drawn by hand
  # (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Abline,
    kind: :stroked,
    roughness: 0.6,
    bowing: 0.5
end

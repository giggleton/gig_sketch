defmodule GigSketch.SketchQuantile do
  @moduledoc false

  # Sketched quantile lines: `Giggly.Geom.Quantile`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Quantile,
    kind: :stroked,
    roughness: 0.7,
    bowing: 0.5,
    media: true
end

defmodule GigSketch.SketchQqLine do
  @moduledoc false

  # Sketched quantile-quantile lines: `Giggly.Geom.Path`'s, drawn by hand, as straight as a
  # reference line (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Path,
    kind: :stroked,
    roughness: 0.6,
    bowing: 0.5,
    maps: [:pressure],
    media: true
end

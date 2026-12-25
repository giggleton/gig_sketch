defmodule GigSketch.SketchPath do
  @moduledoc false

  # Sketched paths: `Giggly.Geom.Path`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Path,
    kind: :stroked,
    roughness: 1,
    maps: [:pressure],
    media: true
end

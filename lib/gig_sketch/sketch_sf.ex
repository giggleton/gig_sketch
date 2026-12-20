defmodule GigSketch.SketchSf do
  @moduledoc false

  # Sketched map features: `Giggly.Geom.Sf`'s, drawn by hand (`GigSketch.SketchGeom`), a polygon
  # with holes a path of rings, each outlined by hand and hatched together, its holes left clear.

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Sf, kind: :filled, roughness: 1
end

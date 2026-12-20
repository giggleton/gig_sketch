defmodule GigSketch.SketchRug do
  @moduledoc false

  # Sketched rugs: `Giggly.Geom.Rug`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Rug, kind: :stroked, roughness: 1
end

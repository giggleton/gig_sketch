defmodule GigSketch.SketchPoint do
  @moduledoc false

  # Sketched points: `Giggly.Geom.Point`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Point,
    kind: :point,
    roughness: 0.5,
    maps: [:roughness]
end

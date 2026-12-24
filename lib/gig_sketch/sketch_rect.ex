defmodule GigSketch.SketchRect do
  @moduledoc false

  # Sketched rectangles: `Giggly.Geom.Rect`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Rect,
    kind: :filled,
    roughness: 1,
    rounded: true,
    maps: [:roughness]
end

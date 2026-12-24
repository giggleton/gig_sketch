defmodule GigSketch.SketchSegment do
  @moduledoc false

  # Sketched segments: `Giggly.Geom.Segment`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Segment,
    kind: :stroked,
    roughness: 1,
    media: true,
    maps: [:roughness]
end

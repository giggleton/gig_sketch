defmodule GigSketch.SketchCurve do
  @moduledoc false

  # Sketched curves: `Giggly.Geom.Curve`'s, drawn by hand (`GigSketch.SketchGeom`), its lines
  # worked out at the panel's size and then handed to the sketch.

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Curve, kind: :stroked, roughness: 1
end

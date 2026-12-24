defmodule GigSketch.SketchStep do
  @moduledoc false

  # Sketched steps: `Giggly.Geom.Step`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Step, kind: :stroked, roughness: 1, media: true
end

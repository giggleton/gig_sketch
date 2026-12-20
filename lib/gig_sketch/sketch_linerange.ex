defmodule GigSketch.SketchLinerange do
  @moduledoc false

  # Sketched line ranges: `Giggly.Geom.Linerange`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Linerange, kind: :stroked, roughness: 0.7
end

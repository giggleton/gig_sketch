defmodule GigSketch.SketchPointrange do
  @moduledoc false

  # Sketched point ranges: `Giggly.Geom.Pointrange`'s, drawn by hand, each point as loops
  # (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Pointrange, kind: :stroked, roughness: 0.7
end

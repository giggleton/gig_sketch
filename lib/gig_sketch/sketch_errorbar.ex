defmodule GigSketch.SketchErrorbar do
  @moduledoc false

  # Sketched error bars: `Giggly.Geom.Errorbar`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Errorbar,
    kind: :stroked,
    roughness: 0.7,
    own_width: true
end

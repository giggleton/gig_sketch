defmodule GigSketch.SketchPolygon do
  @moduledoc false

  # Sketched polygons: `Giggly.Geom.Polygon`'s, drawn by hand (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom, delegate: Giggly.Geom.Polygon, kind: :filled, roughness: 1
end

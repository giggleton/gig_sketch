defmodule GigSketch.SketchContourFilled do
  @moduledoc false

  # Sketched filled contours: `Giggly.Geom.Polygon`'s, drawn by hand, solid with no outline, as
  # ggsketch's are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Polygon,
    kind: :filled,
    roughness: 0.7,
    bowing: 0.5,
    fill_style: :solid,
    looks: [color: :none, fill: {:mix, 0.498}, linewidth: 0.4]
end

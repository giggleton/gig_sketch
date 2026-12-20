defmodule GigSketch.SketchRibbon do
  @moduledoc false

  # Sketched ribbons: `Giggly.Geom.Ribbon`'s, drawn by hand, grey60 with no outline, as
  # ggsketch's are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Ribbon,
    kind: :filled,
    roughness: 1,
    looks: [color: :none, fill: "#999999", linewidth: 0.5]
end

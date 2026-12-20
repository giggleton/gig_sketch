defmodule GigSketch.SketchCrossbar do
  @moduledoc false

  # Sketched crossbars: `Giggly.Geom.Crossbar`'s, drawn by hand, unfilled, as ggsketch's are
  # (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Crossbar,
    kind: :filled,
    roughness: 0.7,
    fill_style: :solid,
    own_width: true,
    looks: [color: "#000000", fill: :none]
end

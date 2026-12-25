defmodule GigSketch.SketchHex do
  @moduledoc false

  # Sketched hexagons: `Giggly.Geom.Hex`'s, drawn by hand, grey50 with no outline, as ggsketch's
  # are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Hex,
    kind: :filled,
    roughness: 1,
    looks: [color: :none, fill: {:mix, 0.498}, linewidth: 0.5]
end

defmodule GigSketch.SketchTile do
  @moduledoc false

  # Sketched tiles: `Giggly.Geom.Tile`'s, drawn by hand, grey65 with no outline, as ggsketch's
  # are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Tile,
    kind: :filled,
    roughness: 1,
    own_width: true,
    rounded: true,
    maps: [:roughness],
    looks: [color: :none, fill: "#A6A6A6", linewidth: 0.5]
end

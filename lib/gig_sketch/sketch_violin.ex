defmodule GigSketch.SketchViolin do
  @moduledoc false

  # Sketched violins: `Giggly.Geom.Violin`'s, drawn by hand, a grey20 outline round a grey70
  # fill, as ggsketch's are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Violin,
    kind: :filled,
    roughness: 1,
    own_width: true,
    looks: [color: {:mix, 0.2}, fill: {:mix, 0.702}]
end

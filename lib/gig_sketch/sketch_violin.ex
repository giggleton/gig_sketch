defmodule GigSketch.SketchViolin do
  @moduledoc false

  # Sketched violins: `Giggly.Geom.Violin`'s, drawn by hand, a grey20 outline round a grey70
  # fill, as ggsketch's are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Violin,
    kind: :filled,
    roughness: 1,
    own_width: true,
    looks: [color: "#333333", fill: "#B3B3B3"]
end

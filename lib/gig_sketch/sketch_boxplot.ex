defmodule GigSketch.SketchBoxplot do
  @moduledoc false

  # Sketched box plots: `Giggly.Geom.Boxplot`'s, drawn by hand, a grey20 outline and no fill, as
  # ggsketch's are (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Boxplot,
    kind: :filled,
    roughness: 0.8,
    fill_style: :solid,
    own_width: true,
    looks: [color: {:mix, 0.2}, fill: :none]
end

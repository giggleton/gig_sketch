defmodule GigSketch.SketchSmooth do
  @moduledoc false

  # Sketched smooths: `Giggly.Geom.Smooth`'s, drawn by hand in ggsketch's blue round a grey60
  # band (`GigSketch.SketchGeom`).

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Smooth,
    kind: :filled,
    roughness: 1,
    looks: [color: "#3366FF", fill: "#999999", linewidth: 1, alpha: 0.4]
end

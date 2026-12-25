defmodule GigSketch.SketchDotplot do
  @moduledoc false

  # Sketched dot plots: `Giggly.Geom.Dotplot`'s, drawn by hand (`GigSketch.SketchGeom`), each dot
  # a loop in its colour, outlined and filled in the theme's ink with a stroke of 0.5, as ggsketch's are, its
  # stacks worked out at the panel's size and then handed to the sketch. A dot plot's marks have a
  # width of their own, its stacks' box across the bins.

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Dotplot,
    kind: :point,
    roughness: 0.6,
    looks: [color: :ink, fill: :ink, stroke: 0.5],
    own_width: true
end

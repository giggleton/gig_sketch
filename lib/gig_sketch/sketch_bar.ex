defmodule GigSketch.SketchBar do
  @moduledoc false

  # Sketched bars: `Giggly.Geom.Bar`'s, drawn by hand (`GigSketch.SketchGeom`). Each is as wide as
  # its `width`, so a dodge sets them side by side within it, as Giggly's bars are dodged.

  use GigSketch.SketchGeom,
    delegate: Giggly.Geom.Bar,
    kind: :filled,
    roughness: 1,
    own_width: true,
    rounded: true,
    maps: [:roughness]
end

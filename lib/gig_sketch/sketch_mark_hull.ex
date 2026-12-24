defmodule GigSketch.SketchMarkHull do
  @moduledoc false

  # Sketched marks round each group: the convex hull of its points, a little
  # larger, drawn by hand (`GigSketch.SketchMark`).

  use GigSketch.SketchMark, shape: :hull
end

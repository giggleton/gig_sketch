defmodule GigSketch.SketchMarkEllipse do
  @moduledoc false

  # Sketched marks round each group: the ellipse through the corners of its points' extent, a little
  # larger, drawn by hand (`GigSketch.SketchMark`).

  use GigSketch.SketchMark, shape: :ellipse
end

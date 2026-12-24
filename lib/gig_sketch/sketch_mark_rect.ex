defmodule GigSketch.SketchMarkRect do
  @moduledoc false

  # Sketched marks round each group: the rectangle round its points' extent, a little
  # larger, drawn by hand (`GigSketch.SketchMark`).

  use GigSketch.SketchMark, shape: :rect
end

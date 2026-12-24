defmodule GigSketch.SketchMarkCircle do
  @moduledoc false

  # Sketched marks round each group: the circle through the corners of its points' extent, its
  # radius the longer way's, a little larger, drawn by hand (`GigSketch.SketchMark`).

  use GigSketch.SketchMark, shape: :circle
end

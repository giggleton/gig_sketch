defmodule GigSketch.SketchEllipse do
  @moduledoc false

  # Sketched ellipses: each row's `a` from its `x` along x and `b` from its `y` along y, drawn by
  # hand (`GigSketch.SketchOval`).

  use GigSketch.SketchOval, radii: [:a, :b]
end

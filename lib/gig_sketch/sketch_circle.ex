defmodule GigSketch.SketchCircle do
  @moduledoc false

  # Sketched circles: each row's `r` from its `x` and `y` along each axis, drawn by hand
  # (`GigSketch.SketchOval`).

  use GigSketch.SketchOval, radii: [:r]
end

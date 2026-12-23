defmodule GigSketch.HeadsTest do
  use ExUnit.Case, async: true

  alias GigSketch.{Heads, Sketch}

  # The heads an arrow and a callout share, `GigSketch.Heads`. Their strokes' wander is matched to
  # ggsketch's by band in the arrow's and the callout's tests, too loose to see a change to how
  # rough a head is drawn; this pins it.

  # Golden: ggsketch 2.0.0 (ggplot2 4.0.3, R 4.6.1), the arrows' and callouts' drawings: a head
  # drawn at 0.6 of its line's roughness, unbowed.
  test "draws a head at 0.6 of its line's roughness, unbowed" do
    sketch = Heads.sketch(%Sketch{roughness: 2, bowing: 1.5, passes: 3})
    assert {sketch.roughness, sketch.bowing, sketch.passes} == {1.2, 0, 3}
  end
end

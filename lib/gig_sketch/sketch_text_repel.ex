if Code.ensure_loaded?(GigRepel) do
  defmodule GigSketch.SketchTextRepel do
    @moduledoc false

    # Repelled text, each label joined to its point by a leader drawn by hand
    # (`GigSketch.SketchRepel`), through gig_repel's text, defined only where gig_repel is.

    use GigSketch.SketchRepel,
      delegate: GigRepel.TextRepel,
      defaults: [
        box_padding: 0.5,
        point_padding: 0.25,
        min_segment_length: 0.3,
        segment_linewidth: 0.4
      ],
      looks: [color: "#000000", size: 3.88],
      rounded: false
  end
end

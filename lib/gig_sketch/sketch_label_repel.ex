if Code.ensure_loaded?(GigRepel) do
  defmodule GigSketch.SketchLabelRepel do
    @moduledoc false

    # Repelled labels, each on a box drawn by hand and joined to its point by a leader drawn by hand
    # (`GigSketch.SketchRepel`), through gig_repel's labels, defined only where gig_repel is. A
    # box's padding is ggsketch's 0.09 inches.

    use GigSketch.SketchRepel,
      delegate: GigRepel.LabelRepel,
      defaults: [
        box_padding: 0.6,
        point_padding: 0.25,
        min_segment_length: 0.3,
        segment_linewidth: 0.4,
        label_padding: {0.09, :in}
      ],
      looks: [color: "#000000", fill: "#FFFFFF", size: 3.88, linewidth: 0.4],
      rounded: true
  end
end

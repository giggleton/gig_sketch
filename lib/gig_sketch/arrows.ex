defmodule GigSketch.Arrows do
  @moduledoc false

  # A panel's sketched arrows (`GigSketch.SketchArrow`), each its tail and tip in the panel's
  # units and its colour, opacity, width in points and label, worked out in points once the
  # panel's size is known and drawn as ggsketch 2.0.0's drawings show them:
  #
  #   * the shaft is a quadratic Bézier through 40 places from the tail to the tip, its control
  #     the middle of the two moved across the arrow by half the curvature of its length, both
  #     in the panel's units, so an arrow bends by the panel's shape; `:auto` is 0.3 to the
  #     arrow's left where it runs right or straight up or down, to its right where it runs left.
  #     It is drawn by hand as a line is (`GigSketch.Sketch`);
  #   * each head points along the shaft's end, away from the control, `length` long, or 22% of
  #     the straight distance from tail to tip between 0.07 and 0.2 inches, its sides `half_angle`
  #     from the shaft: an open triangle its two sides drawn as one stroke, a bar a stroke 1.4
  #     times its length across the tip, each drawn by hand at 0.6 of the roughness, unbowed; a
  #     filled triangle, a barb (notched 1.25 of its length back, so a kite) and a fishtail
  #     (notched 0.35 back) each a polygon drawn once by hand at 0.6 of the roughness, unbowed,
  #     filled solid in the arrow's colour; a dot a filled circle, not drawn by hand, its radius
  #     0.45 of its length;
  #   * a label is moved back from its tail by `label_gap` of the panel's width and height along
  #     each axis the arrow runs, the way its text was justified.
  #
  # Each arrow's shaft and heads are drawn in turn, so a later arrow lies over an earlier, and the
  # labels after them all, over every arrow.

  alias Giggly.Drawing.{Circle, Line, Polygon, Translation}
  alias GigSketch.Sketch

  @enforce_keys [:arrows, :arrow, :sketch]
  defstruct @enforce_keys

  @typedoc "The layer's arrow options: its bend, head, head's size and ends, and labels' gap."
  @type arrow :: %{
          curvature: number() | :auto,
          head: atom(),
          length: number() | :auto,
          half_angle: float(),
          ends: :last | :first | :both,
          label_gap: number()
        }

  @type t :: %__MODULE__{arrows: [map()], arrow: arrow(), sketch: Sketch.t()}

  @shaft_places 40
  @auto_curvature 0.3
  @head_share 0.22
  @shortest_head 0.07 * 72
  @longest_head 0.2 * 72
  @head_roughness 0.6
  @barb_notch 1.25
  @fishtail_notch 0.35
  @dot_share 0.45
  @bar_share 0.7

  defimpl Giggly.Drawing do
    def draw(drawing, size), do: GigSketch.Arrows.draw(drawing, size)
  end

  @doc false
  @spec draw(t(), {float(), float()}) :: [Giggly.Drawing.primitive() | Giggly.Drawing.t()]
  def draw(%__MODULE__{} = drawing, {width, height} = size) do
    arrows =
      Enum.flat_map(drawing.arrows, fn arrow ->
        %{tail: {tail_x, tail_y}, tip: {tip_x, tip_y}} = arrow
        bend = bend(drawing.arrow.curvature, tip_x - tail_x)
        control_x = (tail_x + tip_x) / 2 - (tip_y - tail_y) * bend / 2
        control_y = (tail_y + tip_y) / 2 + (tip_x - tail_x) * bend / 2
        tail = {tail_x * width, tail_y * height}
        tip = {tip_x * width, tip_y * height}
        control = {control_x * width, control_y * height}

        shaft(tail, control, tip, arrow, drawing.sketch, size) ++
          heads(tail, control, tip, arrow, drawing, size)
      end)

    arrows ++
      Enum.flat_map(drawing.arrows, fn arrow ->
        label(arrow.label, drawing.arrow.label_gap, size)
      end)
  end

  defp bend(:auto, across) when across < 0, do: -@auto_curvature
  defp bend(:auto, _across), do: @auto_curvature
  defp bend(curvature, _across), do: curvature

  defp shaft(tail, control, tip, arrow, sketch, size) do
    points =
      Enum.map(0..(@shaft_places - 1), fn step ->
        bezier(tail, control, tip, step / (@shaft_places - 1))
      end)

    Sketch.restyle(sketch, [line(points, arrow)], size)
  end

  defp bezier({from_x, from_y}, {control_x, control_y}, {to_x, to_y}, time) do
    {(1 - time) ** 2 * from_x + 2 * (1 - time) * time * control_x + time ** 2 * to_x,
     (1 - time) ** 2 * from_y + 2 * (1 - time) * time * control_y + time ** 2 * to_y}
  end

  defp line(points, arrow),
    do: %Line{
      points: points,
      color: arrow.color,
      opacity: arrow.opacity,
      stroke_width: arrow.width
    }

  # The heads at each end the layer heads, the last's first.
  defp heads(tail, control, tip, arrow, drawing, size) do
    options = drawing.arrow
    length = head_length(options.length, tail, tip)

    head_sketch = %{
      drawing.sketch
      | roughness: drawing.sketch.roughness * @head_roughness,
        bowing: 0
    }

    last = if options.ends in [:last, :both], do: [{tip, control, tail}], else: []
    first = if options.ends in [:first, :both], do: [{tail, control, tip}], else: []

    Enum.flat_map(last ++ first, fn {end_point, control, other} ->
      angle = direction(end_point, control, other)
      head(options.head, end_point, angle, length, options.half_angle, arrow, head_sketch, size)
    end)
  end

  defp head_length(:auto, tail, tip),
    do: (@head_share * distance(tail, tip)) |> min(@longest_head) |> max(@shortest_head)

  defp head_length(length, _tail, _tip), do: length

  # The way the shaft points at its end: from the control, or from the other end where the
  # control sits on it.
  defp direction({end_x, end_y}, {control_x, control_y}, {other_x, other_y}) do
    if abs(end_x - control_x) < 1.0e-9 and abs(end_y - control_y) < 1.0e-9,
      do: :math.atan2(end_y - other_y, end_x - other_x),
      else: :math.atan2(end_y - control_y, end_x - control_x)
  end

  defp head(:dot, {x, y}, _angle, length, _half_angle, arrow, _sketch, _size) do
    [
      %Circle{
        x: x,
        y: y,
        radius: @dot_share * length,
        fill: arrow.color,
        fill_opacity: arrow.opacity,
        color: :none
      }
    ]
  end

  defp head(:bar, {x, y}, angle, length, _half_angle, arrow, sketch, size) do
    across = {-:math.sin(angle) * @bar_share * length, :math.cos(angle) * @bar_share * length}
    stroke = [moved({x, y}, across, -1), moved({x, y}, across, 1)]
    Sketch.restyle(sketch, [line(stroke, arrow)], size)
  end

  defp head(:triangle_open, tip, angle, length, half_angle, arrow, sketch, size) do
    {left, right} = sides(tip, angle, length, half_angle)
    Sketch.restyle(sketch, [line([left, tip, right], arrow)], size)
  end

  defp head(:triangle_filled, tip, angle, length, half_angle, arrow, sketch, size) do
    {left, right} = sides(tip, angle, length, half_angle)
    filled([left, tip, right], arrow, sketch, size)
  end

  defp head(notched, tip, angle, length, half_angle, arrow, sketch, size) do
    {left, right} = sides(tip, angle, length, half_angle)
    notch = notch(notched) * length
    back = moved(tip, {:math.cos(angle) * notch, :math.sin(angle) * notch}, -1)
    filled([tip, left, back, right], arrow, sketch, size)
  end

  defp notch(:barb), do: @barb_notch
  defp notch(:fishtail), do: @fishtail_notch

  # The ends of a head's two sides, each `half_angle` either side of the shaft behind the tip.
  defp sides(tip, angle, length, half_angle) do
    {moved(
       tip,
       {:math.cos(angle - half_angle) * length, :math.sin(angle - half_angle) * length},
       -1
     ),
     moved(
       tip,
       {:math.cos(angle + half_angle) * length, :math.sin(angle + half_angle) * length},
       -1
     )}
  end

  # A head filled solid in the arrow's colour inside its one outline stroke.
  defp filled(points, arrow, sketch, size) do
    polygon = %Polygon{
      points: points,
      fill: arrow.color,
      fill_opacity: arrow.opacity,
      color: arrow.color,
      color_opacity: arrow.opacity,
      stroke_width: arrow.width
    }

    Sketch.restyle(%{sketch | passes: 1, fill_style: :solid}, [polygon], size)
  end

  defp label(:none, _gap, _size), do: []

  defp label(%{primitives: primitives, sides: {across, up}}, gap, {width, height}),
    do: [
      %Translation{offset: {-across * gap * width, -up * gap * height}, primitives: primitives}
    ]

  defp moved({x, y}, {across, up}, sign), do: {x + sign * across, y + sign * up}

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)
end

defmodule GigSketch.Callouts do
  @moduledoc false

  # A panel's sketched callouts (`GigSketch.SketchCallout`), each its centre and target in the
  # panel's units, its label's half width and half height in points and what draws the label, and
  # its colour, opacity, fill and width, worked out in points once the panel's size is known and
  # drawn as ggsketch 2.0.0's drawings show them, each callout whole before the next:
  #
  #   * its leader, where it has a target, from where the line from its centre to its target
  #     leaves its box, taken as square, to the target, where the two lie more than 0.001 in
  #     apart: `:straight`; `:elbow`, across to the target's x and then up or down to it; or
  #     `:curved`, a quadratic Bézier through 24 places, its control the middle of the two moved
  #     across the leader by half `curvature` of its length, in points; drawn by hand as a line
  #     is (`GigSketch.Sketch`);
  #   * its head at the target, pointing along the leader's last stretch, `length` long, or 22%
  #     of the leader's straight length between 0.07 and 0.18 inches, drawn as `GigSketch.Heads`
  #     draws one;
  #   * its box, its label's half width and half height and `padding` more, its corners rounded by
  #     `corner_radius` (`GigSketch.Sketch`), filled solid inside its first stroke, then outlined;
  #   * its label, centred on its place.

  alias Giggly.Drawing.Rectangle
  alias GigSketch.{Heads, Sketch}

  @curve_places 24
  @longest_head 0.18 * 72
  @shortest_leader 0.001 * 72
  @least_turn 1.0e-6

  @enforce_keys [:callouts, :callout, :sketch]
  defstruct @enforce_keys

  @typedoc "The layer's callout options: its head's, and its padding in points and leaders'."
  @type callout :: %{
          head: atom(),
          length: number() | :auto,
          half_angle: float(),
          padding: number(),
          leader: :straight | :elbow | :curved,
          curvature: number()
        }

  @type t :: %__MODULE__{callouts: [map()], callout: callout(), sketch: Sketch.t()}

  defimpl Giggly.Drawing do
    def draw(drawing, size), do: GigSketch.Callouts.draw(drawing, size)
  end

  @doc false
  @spec draw(t(), {float(), float()}) :: [Giggly.Drawing.primitive() | Giggly.Drawing.t()]
  def draw(%__MODULE__{} = drawing, {width, height} = size) do
    Enum.flat_map(drawing.callouts, fn callout ->
      {centre_x, centre_y} = callout.centre
      centre = {centre_x * width, centre_y * height}
      {half_width, half_height} = callout.label.half
      half = {half_width + drawing.callout.padding, half_height + drawing.callout.padding}

      leader(callout, centre, half, drawing, size) ++
        box(callout, centre, half, drawing.sketch, size) ++ callout.label.primitives
    end)
  end

  defp leader(%{target: :none}, _centre, _half, _drawing, _size), do: []

  defp leader(callout, centre, half, drawing, {width, height} = size) do
    {target_x, target_y} = callout.target
    target = {target_x * width, target_y * height}
    start = edge(centre, half, target)
    span = distance(start, target)

    if span > @shortest_leader do
      options = drawing.callout
      points = path(options.leader, start, target, options.curvature)
      {before_x, before_y} = Enum.at(points, -2)
      angle = :math.atan2(target_y * height - before_y, target_x * width - before_x)
      length = Heads.length(options.length, span, @longest_head)

      Sketch.restyle(drawing.sketch, [Heads.line(points, callout)], size) ++
        Heads.draw(options, target, angle, length, callout, Heads.sketch(drawing.sketch), size)
    else
      []
    end
  end

  # Where the line from the centre toward the target leaves the box, taken as square.
  defp edge({centre_x, centre_y}, {half_width, half_height}, {target_x, target_y}) do
    angle = :math.atan2(target_y - centre_y, target_x - centre_x)

    reach =
      min(
        half_width / max(abs(:math.cos(angle)), @least_turn),
        half_height / max(abs(:math.sin(angle)), @least_turn)
      )

    {centre_x + :math.cos(angle) * reach, centre_y + :math.sin(angle) * reach}
  end

  defp path(:straight, start, target, _curvature), do: [start, target]

  defp path(:elbow, {_start_x, start_y} = start, {target_x, _target_y} = target, _curvature),
    do: [start, {target_x, start_y}, target]

  defp path(:curved, {start_x, start_y}, {target_x, target_y}, curvature) do
    across = target_x - start_x
    up = target_y - start_y
    control_x = (start_x + target_x) / 2 - up * curvature / 2
    control_y = (start_y + target_y) / 2 + across * curvature / 2

    Enum.map(0..(@curve_places - 1), fn step ->
      time = step / (@curve_places - 1)
      rest = 1 - time

      {rest ** 2 * start_x + 2 * rest * time * control_x + time ** 2 * target_x,
       rest ** 2 * start_y + 2 * rest * time * control_y + time ** 2 * target_y}
    end)
  end

  defp box(callout, {centre_x, centre_y}, {half_width, half_height}, sketch, size) do
    rectangle = %Rectangle{
      xmin: centre_x - half_width,
      xmax: centre_x + half_width,
      ymin: centre_y - half_height,
      ymax: centre_y + half_height,
      fill: callout.fill,
      fill_opacity: callout.fill_opacity,
      color: callout.color,
      color_opacity: callout.opacity,
      stroke_width: callout.width
    }

    Sketch.restyle(sketch, [rectangle], size)
  end

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)
end

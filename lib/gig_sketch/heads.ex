defmodule GigSketch.Heads do
  @moduledoc false

  # The heads ggsketch 2.0.0 puts on its arrows and its callouts' leaders, shared by the arrow
  # (`GigSketch.Arrows`) and the callout (`GigSketch.Callouts`), from what its drawings show. A
  # layer's head options are its `head`, its `length` in points or `:auto`, and its sides'
  # `half_angle` in radians either side of the line it ends; `draw/6` draws one at a point,
  # pointing along an angle, in a mark's colour, opacity and width in points:
  #
  #   * an open triangle is its two sides drawn as one stroke, a bar a stroke 1.4 times its length
  #     across its point, each drawn by hand at 0.6 of the roughness, unbowed (`sketch/1`);
  #   * a filled triangle, a barb (notched 1.25 of its length back, so a kite) and a fishtail
  #     (notched 0.35 back) are each a polygon drawn once by hand at 0.6 of the roughness,
  #     unbowed, filled solid in the mark's colour;
  #   * a dot is a filled circle, not drawn by hand, its radius 0.45 of its length.
  #
  # An `:auto` length is 22% of the distance the line spans, held between 0.07 inches and the
  # longest the layer allows (`length/3`).

  alias Giggly.Drawing.{Circle, Line, Polygon}
  alias GigSketch.{Sketch, SketchGeom}

  @heads [:triangle_open, :triangle_filled, :barb, :fishtail, :dot, :bar]
  @points_per_millimetre 72 / 25.4
  @head_share 0.22
  @shortest_head 0.07 * 72
  @head_roughness 0.6
  @barb_notch 1.25
  @fishtail_notch 0.35
  @dot_share 0.45
  @bar_share 0.7

  @typedoc "A layer's head: its kind, its length in points or `:auto`, its sides' half angle."
  @type t :: %{head: atom(), length: number() | :auto, half_angle: float()}

  @typedoc "The colour, opacity and width in points a head is drawn in."
  @type look :: %{color: String.t() | :none, opacity: number() | nil, width: number()}

  # The head options, `longest` naming the longest an `:auto` head is drawn, in words.
  @doc false
  @spec options(String.t()) :: keyword()
  def options(longest) do
    [
      arrow_head: [
        type: {:in, @heads},
        default: :triangle_open,
        doc:
          "The head: `:triangle_open`, two strokes; `:triangle_filled`; `:barb`, a kite; " <>
            "`:fishtail`, a triangle notched at its back; `:dot`; or `:bar`, a stroke across."
      ],
      arrow_length: [
        type: {:custom, SketchGeom, :validate_gap, []},
        default: :auto,
        doc:
          "Each head's length in millimetres, above 0, or `:auto`, 22% of the length it ends " <>
            "between about 1.8 and #{longest} mm."
      ],
      arrow_angle: [
        type: {:custom, SketchGeom, :validate_number, []},
        default: 25,
        doc: "The angle in degrees between each side of a head and the line it ends."
      ]
    ]
  end

  # The head a call's validated options set.
  @doc false
  @spec new(keyword()) :: t()
  def new(options) do
    %{
      head: Keyword.fetch!(options, :arrow_head),
      length: points(Keyword.fetch!(options, :arrow_length)),
      half_angle: Keyword.fetch!(options, :arrow_angle) * :math.pi() / 180
    }
  end

  defp points(:auto), do: :auto
  defp points(millimetres), do: millimetres * @points_per_millimetre

  # A head's length in points: as given, or 22% of `span` between 0.07 in and `longest` points.
  @doc false
  @spec length(number() | :auto, number(), number()) :: number()
  def length(:auto, span, longest),
    do: (@head_share * span) |> min(longest) |> max(@shortest_head)

  def length(length, _span, _longest), do: length

  # The sketch a head is drawn with: 0.6 of the mark's roughness, unbowed.
  @doc false
  @spec sketch(Sketch.t()) :: Sketch.t()
  def sketch(sketch), do: %{sketch | roughness: sketch.roughness * @head_roughness, bowing: 0}

  # One head at `point`, pointing along `angle` in radians, `length` points long, drawn with a
  # head's sketch (`sketch/1`) in a box of `size` points.
  @doc false
  @spec draw(t(), {float(), float()}, float(), number(), look(), Sketch.t(), {float(), float()}) ::
          [Giggly.Drawing.primitive()]
  def draw(head, point, angle, length, look, sketch, size),
    do: head(head.head, point, angle, length, head.half_angle, look, sketch, size)

  defp head(:dot, {x, y}, _angle, length, _half_angle, look, _sketch, _size) do
    [
      %Circle{
        x: x,
        y: y,
        radius: @dot_share * length,
        fill: look.color,
        fill_opacity: look.opacity,
        color: :none
      }
    ]
  end

  defp head(:bar, {x, y}, angle, length, _half_angle, look, sketch, size) do
    across = {-:math.sin(angle) * @bar_share * length, :math.cos(angle) * @bar_share * length}
    stroke = [moved({x, y}, across, -1), moved({x, y}, across, 1)]
    Sketch.restyle(sketch, [line(stroke, look)], size)
  end

  defp head(:triangle_open, tip, angle, length, half_angle, look, sketch, size) do
    {left, right} = sides(tip, angle, length, half_angle)
    Sketch.restyle(sketch, [line([left, tip, right], look)], size)
  end

  defp head(:triangle_filled, tip, angle, length, half_angle, look, sketch, size) do
    {left, right} = sides(tip, angle, length, half_angle)
    filled([left, tip, right], look, sketch, size)
  end

  defp head(notched, tip, angle, length, half_angle, look, sketch, size) do
    {left, right} = sides(tip, angle, length, half_angle)
    notch = notch(notched) * length
    back = moved(tip, {:math.cos(angle) * notch, :math.sin(angle) * notch}, -1)
    filled([tip, left, back, right], look, sketch, size)
  end

  defp notch(:barb), do: @barb_notch
  defp notch(:fishtail), do: @fishtail_notch

  # The ends of a head's two sides, each `half_angle` either side of the line behind its tip.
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

  # A head filled solid in the mark's colour inside its one outline stroke.
  defp filled(points, look, sketch, size) do
    polygon = %Polygon{
      points: points,
      fill: look.color,
      fill_opacity: look.opacity,
      color: look.color,
      color_opacity: look.opacity,
      stroke_width: look.width
    }

    Sketch.restyle(%{sketch | passes: 1, fill_style: :solid}, [polygon], size)
  end

  # A line through `points` in a mark's look.
  @doc false
  @spec line([{float(), float()}], look()) :: Line.t()
  def line(points, look),
    do: %Line{points: points, color: look.color, opacity: look.opacity, stroke_width: look.width}

  defp moved({x, y}, {across, up}, sign), do: {x + sign * across, y + sign * up}
end

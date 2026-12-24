defmodule GigSketch.Brackets do
  @moduledoc false

  # A panel's sketched brackets (`GigSketch.SketchBracket`), each its two ends in the panel's
  # units and its colour, opacity, width in points (`:none` where it has none), line type and
  # label, worked out in points once the panel's size is known and drawn as ggsketch 2.0.0's
  # drawings show them: one path from a tip below its left end, up to that end, across to its
  # right end and down to a tip below it, each tip `tip_length` of the panel's height down the
  # page, drawn by hand as a line is (`GigSketch.Sketch`); then its label, moved from the left end
  # half way to the right, over the bracket's middle. Each bracket and its label are drawn in turn,
  # so a later bracket lies over an earlier one's label.

  alias Giggly.Drawing.{Line, Translation}
  alias GigSketch.Sketch

  @enforce_keys [:brackets, :tip_length, :sketch]
  defstruct @enforce_keys

  @type t :: %__MODULE__{brackets: [map()], tip_length: number(), sketch: Sketch.t()}

  defimpl Giggly.Drawing do
    def draw(drawing, size), do: GigSketch.Brackets.draw(drawing, size)
  end

  @doc false
  @spec draw(t(), {float(), float()}) :: [Giggly.Drawing.primitive() | Giggly.Drawing.t()]
  def draw(%__MODULE__{} = drawing, {width, height} = size) do
    tip = drawing.tip_length * height

    Enum.flat_map(drawing.brackets, fn bracket ->
      %{left: {left_x, left_y}, right: {right_x, right_y}} = bracket
      left = {left_x * width, left_y * height}
      right = {right_x * width, right_y * height}

      stroke(bracket, [below(left, tip), left, right, below(right, tip)], drawing.sketch, size) ++
        label(bracket.label, (right_x - left_x) / 2 * width)
    end)
  end

  # A bracket missing its width is drawn as its label alone.
  defp stroke(%{width: :none}, _points, _sketch, _size), do: []

  defp stroke(bracket, points, sketch, size) do
    line = %Line{
      points: points,
      color: bracket.color,
      opacity: bracket.opacity,
      stroke_width: bracket.width,
      dashes: bracket.dashes
    }

    Sketch.restyle(sketch, [line], size)
  end

  defp below({x, y}, tip), do: {x, y - tip}

  defp label(:none, _across), do: []

  defp label(primitives, across),
    do: [%Translation{offset: {across, 0.0}, primitives: primitives}]
end

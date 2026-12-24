defmodule GigSketch.HandMoved do
  @moduledoc false

  # A panel's repelled labels drawn by hand: a drawing (`Giggly.Drawing`) round the one gig_repel's
  # geom returns, which lays the labels out once the panel's size is known. Drawn, it draws that
  # one at the same size and takes what it returns: each label moved to where it settled, a
  # `Giggly.Drawing.Translation`, and each leader. A `Giggly.Drawing.Styled` round a moved label
  # would leave it as it is, since what is moved has no shape, so the style goes inside the move,
  # round what is moved: the box is drawn by hand (`GigSketch.LabelBox`) and the text, which has no
  # shape, as it is. Each leader is drawn by the sketch. Each is styled on its own, so no two wobble
  # alike.

  alias Giggly.Drawing.{Styled, Translation}
  alias GigSketch.{LabelBox, Sketch}

  @enforce_keys [:drawing, :sketch, :corner_radius]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          drawing: Giggly.Drawing.t(),
          sketch: Sketch.t(),
          corner_radius: number()
        }

  defimpl Giggly.Drawing do
    def draw(moved, size), do: GigSketch.HandMoved.draw(moved, size)
  end

  @doc false
  @spec draw(t(), {float(), float()}) :: [Styled.t() | Translation.t()]
  def draw(%__MODULE__{sketch: sketch} = moved, size) do
    box = %LabelBox{sketch: sketch, corner_radius: moved.corner_radius}

    moved.drawing
    |> Giggly.Drawing.draw(size)
    |> Enum.map(fn
      %Translation{primitives: primitives} = label ->
        %{label | primitives: [%Styled{primitives: primitives, style: box}]}

      leader ->
        %Styled{primitives: [leader], style: sketch}
    end)
  end
end

defmodule GigSketch.Corners do
  @moduledoc false

  # A four-sided shape's corners rounded as ggsketch 2.0.0 rounds its rectangles', whichever way
  # the shape is turned: a sketched rectangle's (`GigSketch.Sketch`) and a repelled label's box's
  # (`GigSketch.LabelBox`). Each corner is a quarter of an ellipse, `share` of half of each of its
  # two sides along them, drawn through `@corner_points` places evenly round it.

  @type place :: {float(), float()}

  # How many places each corner is drawn through, as ggsketch's, one every 18°.
  @corner_points 6

  # The four `corners`, in order round the shape, each rounded from the side before it to the side
  # after it. A place given twice running, every corner's at a share of 0 and where two corners
  # meet at 1, is given once, so a share of 0 gives the four corners alone.
  @doc false
  @spec rounded([place()], number()) :: [place()]
  def rounded([first, second, third, fourth], share) do
    [
      {fourth, first, second},
      {first, second, third},
      {second, third, fourth},
      {third, fourth, first}
    ]
    |> Enum.flat_map(fn {before, corner, next} -> quarter(before, corner, next, share) end)
    |> distinct()
  end

  # From `share` of half the way back along the side before the corner to as far along the side
  # after it, round the middle both reach to.
  defp quarter(before, {corner_x, corner_y} = corner, next, share) do
    {back_x, back_y} = along(corner, before, share / 2)
    {on_x, on_y} = along(corner, next, share / 2)

    Enum.map(0..(@corner_points - 1), fn step ->
      angle = step / (@corner_points - 1) * :math.pi() / 2
      {back, on} = {1 - :math.sin(angle), 1 - :math.cos(angle)}
      {corner_x + back_x * back + on_x * on, corner_y + back_y * back + on_y * on}
    end)
  end

  defp along({from_x, from_y}, {to_x, to_y}, share),
    do: {(to_x - from_x) * share, (to_y - from_y) * share}

  # A ring's places, each given once where it follows the same place, within a millionth of a
  # point, the last where it is the first.
  @doc false
  @spec distinct([place()]) :: [place()]
  def distinct([first | _rest] = ring) do
    kept =
      Enum.reduce(ring, [], fn place, kept ->
        if kept != [] and same?(place, hd(kept)), do: kept, else: [place | kept]
      end)

    case Enum.reverse(kept) do
      [_only] = once -> once
      places -> if same?(List.last(places), first), do: Enum.drop(places, -1), else: places
    end
  end

  defp same?({x, y}, {other_x, other_y}),
    do: abs(x - other_x) <= 1.0e-6 and abs(y - other_y) <= 1.0e-6
end

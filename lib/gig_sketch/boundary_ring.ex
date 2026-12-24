defmodule GigSketch.BoundaryRing do
  @moduledoc false

  # The ring a mark draws round a group's points (`GigSketch.SketchMark`), worked out in the
  # axes' units as ggsketch 2.0.0's drawings show its marks:
  #
  #   * `:rect`, the points' extent, each half side made `expand` longer;
  #   * `:ellipse`, the ellipse round the extent's middle through the extent's corners, each radius
  #     √2 of a half side, made `expand` longer; `:circle`, the same with the longer half side both
  #     ways, a circle only where the axes are scaled alike;
  #   * `:hull`, the points' convex hull, each corner moved `expand` farther from the corners' mean.
  #
  # A half side of 0 is half the other, and where both are 0 the extent is 1 wide and 0.5 tall, so
  # points in a line, or all at one place, still have a mark round them. A group of one point has
  # none, and a hull needs three points, two of them apart.

  @type shape :: :circle | :ellipse | :rect | :hull
  @type point :: {number(), number()}

  # How many places a circle's or an ellipse's ring goes through, evenly round it, as ggsketch's
  # does: 64 with its first again as its last.
  @places 63

  @doc false
  @spec ring(shape(), [point()], number()) :: [point()]
  def ring(:hull, [_first, _second, _third | _rest] = points, expand) do
    case hull(points) do
      [_alone] -> []
      corners -> spread(corners, expand)
    end
  end

  def ring(shape, [_first, _second | _rest] = points, expand) when shape != :hull do
    {{left, right}, {bottom, top}} = extent(points)
    {across, up} = half_sides((right - left) / 2, (top - bottom) / 2)
    round({(left + right) / 2, (bottom + top) / 2}, radii(shape, across, up), 1 + expand, shape)
  end

  def ring(_shape, points, _expand) when is_list(points), do: []

  # The least and greatest x, and the least and greatest y, of some points.
  @doc false
  @spec extent([point(), ...]) :: {{number(), number()}, {number(), number()}}
  def extent([_first | _rest] = points) do
    {xs, ys} = Enum.unzip(points)
    {Enum.min_max(xs), Enum.min_max(ys)}
  end

  defp half_sides(across, up) when across == 0 and up == 0, do: {0.5, 0.25}
  defp half_sides(across, up) when across == 0, do: {up / 2, up}
  defp half_sides(across, up) when up == 0, do: {across, across / 2}
  defp half_sides(across, up), do: {across, up}

  defp radii(:rect, across, up), do: {across, up}
  defp radii(:ellipse, across, up), do: {:math.sqrt(2) * across, :math.sqrt(2) * up}

  defp radii(:circle, across, up) do
    radius = :math.sqrt(2) * max(across, up)
    {radius, radius}
  end

  # The ring round a middle, anticlockwise: a rectangle's from its bottom left, an oval's from its
  # right.
  defp round({middle_x, middle_y}, {across, up}, scale, :rect) do
    Enum.map([{-1, -1}, {1, -1}, {1, 1}, {-1, 1}], fn {side_x, side_y} ->
      {middle_x + side_x * across * scale, middle_y + side_y * up * scale}
    end)
  end

  defp round({middle_x, middle_y}, {across, up}, scale, _oval) do
    Enum.map(0..(@places - 1), fn place ->
      angle = 2 * :math.pi() * place / @places
      {middle_x + across * scale * :math.cos(angle), middle_y + up * scale * :math.sin(angle)}
    end)
  end

  defp spread(corners, expand) do
    count = length(corners)
    {xs, ys} = Enum.unzip(corners)
    {middle_x, middle_y} = {Enum.sum(xs) / count, Enum.sum(ys) / count}

    Enum.map(corners, fn {x, y} ->
      {middle_x + (x - middle_x) * (1 + expand), middle_y + (y - middle_y) * (1 + expand)}
    end)
  end

  # The convex hull's corners, anticlockwise from the leftmost: the edge under the points and the
  # edge over them, each walked in order of x (Andrew's monotone chain), a point on an edge
  # between two corners left out.
  defp hull(points) do
    case points |> Enum.uniq_by(fn {x, y} -> {x / 1, y / 1} end) |> Enum.sort() do
      [alone] -> [alone]
      sorted -> edge(sorted) ++ edge(Enum.reverse(sorted))
    end
  end

  # One edge's corners but its last, which the other edge begins with.
  defp edge(points) do
    points
    |> Enum.reduce([], fn point, corners -> [point | turned(corners, point)] end)
    |> tl()
    |> Enum.reverse()
  end

  # The corners so far, less those the way on to `point` does not turn left at.
  defp turned([last, before | rest] = corners, point) do
    if turn(before, last, point) > 0, do: corners, else: turned([before | rest], point)
  end

  defp turned(corners, _point), do: corners

  defp turn({from_x, from_y}, {x, y}, {to_x, to_y}),
    do: (x - from_x) * (to_y - from_y) - (y - from_y) * (to_x - from_x)
end

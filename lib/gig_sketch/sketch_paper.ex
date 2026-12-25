defmodule GigSketch.SketchPaper do
  @moduledoc false

  # ggsketch's papers: a theme's rectangle filled with a paper's ground and ruled, dotted or
  # blotched over it, a style (`Giggly.Drawing.Style`), so the ruling keeps its spacing whatever the
  # panel's size. The rulings are ggsketch 2.0.0's as `paper_primitives()` prints them:
  #
  #   * `:notebook`, a line every 0.28 in down from the top, and a margin line 0.08 of the way across;
  #   * `:graph`, `:blueprint` and `:chalkboard`, lines every 0.12, 0.16 and 0.18 in from the left
  #     and the bottom, every fifth one stronger;
  #   * `:dotted`, a dot 0.007 in in radius every 0.18 in from the left and the bottom;
  #   * `:aged`, seven brown blotches, faint enough to show where they overlap;
  #   * `:kraft`, its ground alone.
  #
  # No line or dot lies on the paper's edge. A blotch is placed at random, from the seed: its middle
  # 0.05 to 0.95 of the way across and up, and its fourteen corners round it at 0.04 to 0.11 of the
  # paper's width and height, each 0.7 to 1.3 as far, the spread ggsketch's 3,150 measured blotches
  # show, but not its very blotches, R's random numbers being its own.
  #
  # A rectangle and a polygon are papered, cut to their own outline, so `coord_radial/2`'s sector is
  # ruled as a panel is; ggsketch leaves that sector white. Any other shape is drawn as it is.

  alias Giggly.Drawing.{Circle, Line, Path, Polygon, Rectangle}
  alias GigSketch.{Hachure, Rough}

  @points_per_inch 72
  # A line's width in R's `lwd`, 1/96 in, in points.
  @points_per_lwd 0.75
  # How near an edge, in points, a line or a dot is on it.
  @tolerance 1.0e-6

  @papers %{
    notebook: %{ground: "#FCFBF7", ink: :none, ruling: :lines},
    graph: %{ground: "#FCFBF7", ink: :none, ruling: {:grid, 0.12, "#D2E2D2", "#A9C9A9"}},
    dotted: %{ground: "#FCFBF7", ink: :none, ruling: :dots},
    aged: %{ground: "#F2E7CE", ink: :none, ruling: :blotches},
    blueprint: %{ground: "#16324F", ink: "#EAF2FB", ruling: {:grid, 0.16, "#3E6286", "#82A3C5"}},
    chalkboard: %{ground: "#28332C", ink: "#EDEAE0", ruling: {:grid, 0.18, "#46564A", "#5F7363"}},
    kraft: %{ground: "#B49A73", ink: :none, ruling: :none}
  }
  @kinds [:notebook, :graph, :dotted, :aged, :blueprint, :chalkboard, :kraft]

  @notebook_spacing 0.28
  @notebook_line "#AEC8E2"
  @margin_share 0.08
  @margin_line "#E2A9A9"

  @grid_weight 0.4
  @strong_grid_weight 0.64
  @strong_every 5

  @dot_spacing 0.18
  @dot_radius 0.007
  # R's grey72.
  @dot "#B8B8B8"

  @blotches 7
  @blotch_corners 14
  @blotch "#6B5836"
  @blotch_opacity {0.05, 0.12}
  @blotch_middle {0.05, 0.95}
  @blotch_radius {0.04, 0.11}
  @blotch_wobble {0.7, 1.3}

  @enforce_keys [:kind, :seed]
  defstruct @enforce_keys

  @type kind :: :notebook | :graph | :dotted | :aged | :blueprint | :chalkboard | :kraft
  @type t :: %__MODULE__{kind: kind(), seed: integer()}

  defimpl Giggly.Drawing.Style do
    def restyle(paper, shapes, _size), do: GigSketch.SketchPaper.restyle(paper, shapes)
  end

  @doc false
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  # A paper's ground, and what is written on it: `:none` for a pale one, whose text is the theme's.
  @doc false
  @spec ground(kind()) :: String.t()
  def ground(kind), do: Map.fetch!(@papers, kind).ground

  @doc false
  @spec ink(kind()) :: String.t() | :none
  def ink(kind), do: Map.fetch!(@papers, kind).ink

  # Whether a paper has lines or dots of its own to read a value by, so its plot draws no grid.
  @doc false
  @spec ruled?(kind()) :: boolean()
  def ruled?(kind), do: Map.fetch!(@papers, kind).ruling not in [:none, :blotches]

  @doc false
  @spec restyle(t(), [Giggly.Drawing.t()]) :: [Giggly.Drawing.t()]
  def restyle(%__MODULE__{} = paper, shapes) do
    ruling = Map.fetch!(@papers, paper.kind).ruling

    Enum.flat_map(shapes, fn shape ->
      case outline(shape) do
        :none -> [shape]
        ring -> [shape | ruled(ruling, ring, bounds(ring), paper.seed)]
      end
    end)
  end

  defp outline(%Rectangle{xmin: left, xmax: right, ymin: bottom, ymax: top}),
    do: [{left, bottom}, {right, bottom}, {right, top}, {left, top}]

  defp outline(%Polygon{points: points}), do: points
  defp outline(_shape), do: :none

  defp bounds(ring) do
    {left, right} = ring |> Enum.map(fn {x, _y} -> x end) |> Enum.min_max()
    {bottom, top} = ring |> Enum.map(fn {_x, y} -> y end) |> Enum.min_max()
    %{left: left, right: right, bottom: bottom, top: top}
  end

  defp ruled(:none, _ring, _bounds, _seed), do: []

  defp ruled(:lines, ring, bounds, _seed) do
    down = steps(bounds.top - bounds.bottom, @notebook_spacing)
    rows = Enum.map(down, fn {_index, distance} -> bounds.top - distance end)
    margin = bounds.left + @margin_share * (bounds.right - bounds.left)

    level(rows, ring, {@notebook_line, 0.5}) ++ upright([margin], ring, {@margin_line, 0.7})
  end

  defp ruled({:grid, spacing, color, strong_color}, ring, bounds, _seed) do
    {strong_columns, columns} = split(bounds.left, bounds.right, spacing)
    {strong_rows, rows} = split(bounds.bottom, bounds.top, spacing)

    Enum.concat([
      upright(columns, ring, {color, @grid_weight}),
      level(rows, ring, {color, @grid_weight}),
      upright(strong_columns, ring, {strong_color, @strong_grid_weight}),
      level(strong_rows, ring, {strong_color, @strong_grid_weight})
    ])
  end

  defp ruled(:dots, ring, bounds, _seed) do
    across = steps(bounds.right - bounds.left, @dot_spacing)

    for {_row, up} <- steps(bounds.top - bounds.bottom, @dot_spacing),
        {_column, along} <- across,
        place = {bounds.left + along, bounds.bottom + up},
        Hachure.covers?([ring], place, :evenodd) do
      {x, y} = place
      %Circle{x: x, y: y, radius: @dot_radius * @points_per_inch, fill: @dot, color: :none}
    end
  end

  defp ruled(:blotches, ring, bounds, seed) do
    {blotches, _random} =
      Enum.map_reduce(1..@blotches, Rough.random(seed, :aged), fn _index, random ->
        blotch(bounds, random)
      end)

    Enum.flat_map(blotches, fn {corners, opacity} ->
      case Hachure.overlap([corners], :winding, [ring], :evenodd) do
        [] -> []
        rings -> [%Path{rings: rings, fill: @blotch, fill_opacity: opacity, color: :none}]
      end
    end)
  end

  # The distances of the lines or dots across a paper `length` points long, each with its number
  # from 1, none on its far edge.
  defp steps(length, spacing) do
    step = spacing * @points_per_inch

    1
    |> Stream.iterate(fn index -> index + 1 end)
    |> Stream.map(fn index -> {index, index * step} end)
    |> Enum.take_while(fn {_index, distance} -> distance < length - @tolerance end)
  end

  # The places of a grid's lines from `low` to `high`, the stronger ones first.
  defp split(low, high, spacing) do
    {strong, plain} =
      (high - low)
      |> steps(spacing)
      |> Enum.split_with(fn {index, _distance} -> rem(index, @strong_every) == 0 end)

    {places(strong, low), places(plain, low)}
  end

  defp places(steps, low), do: Enum.map(steps, fn {_index, distance} -> low + distance end)

  # Level lines at the heights `rows` and upright ones at the places `columns`, cut to the ring.
  defp level(rows, ring, look) do
    Enum.flat_map(rows, fn row ->
      [ring] |> Hachure.across({0.0, row}, 0, :evenodd) |> lines(look)
    end)
  end

  defp upright(columns, ring, look) do
    Enum.flat_map(columns, fn column ->
      [ring] |> Hachure.across({column, 0.0}, 90, :evenodd) |> lines(look)
    end)
  end

  defp lines(runs, {color, weight}) do
    Enum.map(runs, fn {from, to} ->
      %Line{points: [from, to], color: color, stroke_width: weight * @points_per_lwd}
    end)
  end

  defp blotch(bounds, random) do
    width = bounds.right - bounds.left
    height = bounds.top - bounds.bottom
    {across, random} = between(@blotch_middle, random)
    {up, random} = between(@blotch_middle, random)
    {radius, random} = between(@blotch_radius, random)
    {opacity, random} = between(@blotch_opacity, random)

    {corners, random} =
      Enum.map_reduce(1..@blotch_corners, random, fn index, random ->
        {wobble, random} = between(@blotch_wobble, random)
        angle = 2 * :math.pi() * index / @blotch_corners
        reach = wobble * radius
        x = bounds.left + width * (across + reach * :math.cos(angle))
        y = bounds.bottom + height * (up + reach * :math.sin(angle))
        {{x, y}, random}
      end)

    {{corners, opacity}, random}
  end

  defp between({low, high}, random) do
    {share, random} = :rand.uniform_s(random)
    {low + share * (high - low), random}
  end
end

defmodule GigSketch.Pressure do
  @moduledoc false

  # `pressure` as an aesthetic: each line pressed as hard along its length as its rows say, on the
  # layers ggsketch 2.0.0 takes it for, lines, paths, frequency polygons, functions, contours, 2D
  # density contours and quantile-quantile lines (`maps: [:pressure]` in `GigSketch.SketchGeom`).
  #
  # A line's width at a place is its own times its medium's (`GigSketch.Medium`) times the pressure
  # there, as ggsketch's drawings show it: each row's pressure at its share of the line's length,
  # straight between one row and the next, a stroke taking it by the share of its own length, and
  # rows in one place their mean. A row whose pressure is missing is passed over, so the line runs
  # between the rows either side of it, or keeps its nearest row's at an end; a line missing every
  # row's is drawn as one of no pressure. ggsketch does so too, but fails where a line has one
  # row's alone, which here is its pressure all along. A pressure below 0, or that is no number, is
  # refused.
  #
  # Giggly draws the lines, so what a style is handed is their points alone. A line's rows are
  # placed here as Giggly's path places them, its steps round a panel's curves among them
  # (`of_line/4`), and carried in the sketch; once the drawing's size is known, each shape's points
  # are found among them in order (`along/3`), whether Giggly drew the line whole, broken where a
  # row has no place, or a segment at a time. A legend's key is pressed alike all along.

  alias Giggly.DataFrame
  alias Giggly.Drawing.{Line, Segment}
  alias Giggly.Geom.Context
  alias GigSketch.{Sketch, SketchGeom}

  # ggsketch's `scale_pressure_continuous(range = c(0.2, 1.6))`.
  @range {0.2, 1.6}

  @typedoc "Where a line's rows and the steps between them are, a step's pressure missing."
  @type places :: [{{number(), number()}, number() | nil}, ...]

  @typedoc """
  What a sketch's lines are pressed with: nothing, a legend's key one pressure, or a panel's line,
  told from the others by its group, its places.
  """
  @type t :: :none | number() | {group :: term(), places()}

  @typedoc "Pressures at distances along a line, or at shares of its length, in order."
  @type knots :: [{number(), number()}, ...]

  @doc false
  @spec scale_schema() :: keyword()
  def scale_schema do
    [
      range: [
        type: {:custom, SketchGeom, :validate_range, []},
        default: @range,
        doc: "The pressure of the lowest value and of the highest, each 0 or more."
      ]
    ]
  end

  # `Giggly.Plot.continuous_scale/3`'s options for a scale of pressure, from those a call of
  # `function` gives (`GigSketch.SketchGeom.range_scale/4`).
  @doc false
  @spec scale(keyword(), String.t()) :: keyword()
  def scale(options, function),
    do:
      SketchGeom.range_scale(options, function, scale_schema(), "how hard its lines are pressed")

  # The scale a mapped pressure takes unless the plot gives it one.
  @doc false
  @spec default_scales() :: %{pressure: keyword()}
  def default_scales, do: %{pressure: [continuous: [palette: {:rescale, @range}, guide: :none]]}

  # The sketch pressed as a line's rows or a legend's key say.
  @doc false
  @spec pressed(Sketch.t(), t() | nil) :: Sketch.t()
  def pressed(sketch, :none), do: %{sketch | pressure: :none}
  def pressed(sketch, {_group, _places} = pressure), do: %{sketch | pressure: pressure}

  def pressed(sketch, pressure),
    do: %{sketch | pressure: if(missing?(pressure), do: :none, else: checked(pressure))}

  # What one line is pressed with, the `rows` of a panel's frame that `group` holds, in order, of
  # these pressures: `:none` where no row that has a place says.
  @doc false
  @spec of_line(term(), [term()], {DataFrame.t(), [non_neg_integer()]}, Context.t()) :: t()
  def of_line(group, pressures, {frame, rows}, context) do
    places =
      if Enum.all?(pressures, &missing?/1),
        do: [],
        else: frame |> DataFrame.slice(rows) |> places(context)

    if Enum.all?(places, fn {_place, pressure} -> is_nil(pressure) end),
      do: :none,
      else: {group, places}
  end

  # The rows placed in the panel with the steps that follow its curves, each step a copy of the row
  # it starts from, so its pressure is taken out: it lies between its row's and the next's. A row
  # missing its place is left out, its pressure unread.
  defp places(frame, context) do
    rows = Enum.to_list(0..(DataFrame.row_count(frame) - 1)//1)
    placed = Context.munch(context, DataFrame.put(frame, :sketch_row, rows))

    [:x, :y, :pressure, :sketch_row]
    |> Enum.map(fn column -> DataFrame.pull(placed, column) end)
    |> Enum.zip()
    |> Enum.filter(fn {x, y, _pressure, _row} -> is_number(x) and is_number(y) end)
    |> Enum.chunk_by(fn {_x, _y, _pressure, row} -> row end)
    |> Enum.flat_map(fn [{x, y, pressure, _row} | steps] ->
      pressure = if missing?(pressure), do: nil, else: checked(pressure)
      [{{x, y}, pressure} | Enum.map(steps, fn {x, y, _pressure, _row} -> {{x, y}, nil} end)]
    end)
  end

  # Each shape's pressures, one for each of its points, or `:none` for one of no pressure, the
  # shapes a sketch's lines in a box `size` points wide and tall, in the order Giggly draws them.
  @doc false
  @spec along(t(), [Giggly.Drawing.t()], {float(), float()}) :: [:none | [number()]]
  def along(:none, shapes, _size), do: Enum.map(shapes, fn _shape -> :none end)

  def along(pressure, shapes, _size) when is_number(pressure) do
    Enum.map(shapes, fn shape -> Enum.map(points(shape), fn _point -> pressure end) end)
  end

  def along({_group, places}, shapes, {width, height}) do
    {points, pressures} =
      places
      |> Enum.map(fn {{x, y}, pressure} -> {{x * width, y * height}, pressure} end)
      |> Enum.unzip()

    distances = distances(points)
    pressed = Enum.zip(points, at(knots(distances, pressures), distances))

    {along, _left} =
      Enum.map_reduce(shapes, pressed, fn shape, pressed ->
        points = points(shape)
        pressed = from_shape(pressed, points)
        own = Enum.zip_with(pressed, points, fn {_place, pressure}, _point -> pressure end)
        # The next shape starts at this one's last point, a segment, or past it.
        {own, Enum.drop(pressed, length(points) - 1)}
      end)

    along
  end

  # The places from the one a shape's `points` start at, one after another, on.
  defp from_shape([_place | rest] = pressed, points) do
    here =
      Enum.zip_with(pressed, points, fn {{x, y}, _pressure}, {to_x, to_y} ->
        x == to_x and y == to_y
      end)

    if Enum.all?(here) and length(here) == length(points),
      do: pressed,
      else: from_shape(rest, points)
  end

  defp points(%Line{points: points}), do: points
  defp points(%Segment{from: from, to: to}), do: [from, to]

  # A line's pressures at its points as knots at shares of its length, 1 all along where it has
  # none, or no length, as ggsketch presses no dot.
  @doc false
  @spec shares([{number(), number()}], :none | [number()]) :: knots()
  def shares(_points, :none), do: [{0.0, 1.0}]

  def shares(points, pressures) do
    distances = distances(points)
    total = List.last(distances)

    if total == 0,
      do: [{0.0, 1.0}],
      else: distances |> Enum.map(fn distance -> distance / total end) |> knots(pressures)
  end

  # The pressure at each of `places`, in order: straight between the knots either side, or the
  # nearest knot's beyond them.
  @doc false
  @spec at(knots(), [number()]) :: [number()]
  def at([_first | _rest] = knots, places) do
    {pressures, _knots} =
      Enum.map_reduce(places, knots, fn place, knots ->
        knots = from_knot(knots, place)
        {between(knots, place), knots}
      end)

    pressures
  end

  # The knots from the last at or before `place`, or from the first.
  defp from_knot([_knot | [{next, _pressure} | _rest] = knots], place) when next <= place,
    do: from_knot(knots, place)

  defp from_knot(knots, _place), do: knots

  defp between([{start, from}, {finish, to} | _rest], place) when place > start,
    do: from + (to - from) * (place - start) / (finish - start)

  defp between([{_start, pressure} | _rest], _place), do: pressure

  # The places whose pressure is known, those at one place their mean.
  defp knots(places, pressures) do
    places
    |> Enum.zip(pressures)
    |> Enum.reject(fn {_place, pressure} -> is_nil(pressure) end)
    |> Enum.chunk_by(fn {place, _pressure} -> place end)
    |> Enum.map(fn [{place, _pressure} | _rest] = together ->
      total = Enum.sum_by(together, fn {_place, pressure} -> pressure end)
      {place, total / length(together)}
    end)
  end

  # How far along the line each of its points is.
  defp distances(points) do
    lengths = Enum.zip_with(points, tl(points), &distance/2)
    [0.0 | Enum.scan(lengths, &Kernel.+/2)]
  end

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)

  defp missing?(pressure), do: pressure in [nil, :nan]

  defp checked(pressure) do
    case SketchGeom.validate_non_negative(pressure) do
      {:ok, pressure} ->
        pressure

      {:error, _reason} ->
        raise ArgumentError,
              "each row's pressure is a number, 0 or more, but one's is #{inspect(pressure)}"
    end
  end
end

defmodule GigSketch do
  @moduledoc """
  Hand-drawn layers and themes for Giggly: marks drawn as if by pen, their lines wobbling and
  bowing, drawn over more than once, and their fills hatched.

  `geom_sketch_col/3` and `geom_sketch_bar/3` draw bars, `geom_sketch_rect/3` rectangles,
  `geom_sketch_polygon/3` polygons, `geom_sketch_line/3` and `geom_sketch_path/3` lines and
  paths, and `geom_sketch_point/3` points as loops. Each adds a layer to a `Giggly.Plot`, through
  `Giggly.Plot.layer/3`, drawn as Giggly's own geom of that kind draws it and then by hand, so it
  takes Giggly's own options for the marks (`fill:`, `alpha:`, `colour:`, `linewidth:`,
  `position:`) beside its own, checked as Giggly checks its own layers'. `theme_sketch/2` draws
  everything but the marks on cream paper, its frame by hand if asked.

  Each takes the options of the hand: `roughness:`, how far each stroke strays, 0 drawing it
  straight; `bowing:`, how far it bows out across its middle, times its roughness; `n_passes:`,
  how many strokes draw each line; and `seed:`, the seed the strokes are drawn from, so the same
  seed draws the same plot. Those that fill take the options of the fill: `fill_style:`, hatched
  (`:hachure`), cross-hatched (`:cross_hatch`) or `:solid`; `hachure_angle:`, the hatching's angle
  in degrees; `hachure_gap:`, the gap between its lines in millimetres, or `:auto`; and
  `fill_weight:`, its lines' width in millimetres.

      iex> svg =
      ...>   %{"x" => ["a", "b", "c"], "y" => [3, 5, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_col(roughness: 0)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "stroke: #A6A6A6"
      true
  """

  alias Giggly.Plot

  @typedoc "A layer's mapping, as `Giggly.Plot`'s layer functions take one."
  @type mapping :: %{optional(atom()) => term()}

  @doc """
  Adds a layer of bars drawn by hand, each from 0 to its `y`, stacked unless another `position:`
  is given; Giggly's `Giggly.Plot.geom_col/3` draws them, the fill hatched unless `fill_style:`
  says otherwise.

  It needs `:x` and `:y`, and takes `width:`, each bar's width, 0.9 of the spacing of the `x`
  positions unless given, and `just:`, beside the hand's and the fill's options and Giggly's
  options for the marks.

      iex> frame =
      ...>   %{"x" => ["a", "b"], "y" => [3, 5]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_col(width: 0.5)
      ...>   |> Giggly.layer_data()
      iex> Giggly.DataFrame.pull(frame, :xmin)
      [0.75, 1.75]
  """
  @spec geom_sketch_col(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_col(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_col(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_col(plot, %{}, options)

  def geom_sketch_col(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    function = "GigSketch.geom_sketch_col/3"
    {mapping, options} = width(mapping, options, function)
    layer(plot, mapping, stacked(options), {:identity, GigSketch.SketchBar}, function)
  end

  @doc """
  Adds a layer of bars drawn by hand, each as tall as the number of rows at its `x`, stacked
  unless another `position:` is given: `geom_sketch_col/3`'s bars over Giggly's count, as
  `Giggly.Plot.geom_bar/3` counts.

  It needs `:x`, and takes the count's `width:`, each bar's width, 0.9 of the spacing of the `x`
  positions unless given, and `just:`, as `geom_sketch_col/3` does.

      iex> frame =
      ...>   %{"x" => ["a", "b", "a"]}
      ...>   |> Giggly.Plot.new(%{x: :x})
      ...>   |> GigSketch.geom_sketch_bar()
      ...>   |> Giggly.layer_data()
      iex> Giggly.DataFrame.pull(frame, :ymax)
      [2.0, 1.0]
  """
  @spec geom_sketch_bar(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_bar(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_bar(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_bar(plot, %{}, options)

  def geom_sketch_bar(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:count, GigSketch.SketchBar}
    layer(plot, mapping, stacked(options), components, "GigSketch.geom_sketch_bar/3")
  end

  @doc """
  Adds a layer of rectangles drawn by hand, each from its `xmin` to its `xmax` and its `ymin` to
  its `ymax`, as `Giggly.Plot.geom_rect/3` draws them.

  It needs `:xmin`, `:xmax`, `:ymin` and `:ymax`, and takes the hand's and the fill's options
  beside Giggly's options for the marks.
  """
  @spec geom_sketch_rect(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_rect(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_rect(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_rect(plot, %{}, options)

  def geom_sketch_rect(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchRect}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_rect/3")
  end

  @doc """
  Adds a layer of polygons drawn by hand, one for each group through its rows in order, as
  `Giggly.Plot.geom_polygon/3` draws them.

  It needs `:x` and `:y`, and takes the hand's and the fill's options beside Giggly's options for
  the marks.
  """
  @spec geom_sketch_polygon(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_polygon(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_polygon(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_polygon(plot, %{}, options)

  def geom_sketch_polygon(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchPolygon}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_polygon/3")
  end

  @doc """
  Adds a layer of lines drawn by hand, one for each group through its rows in order of `x`, as
  `Giggly.Plot.geom_line/3` draws them.

  It needs `:x` and `:y`, and takes the line's options, `orientation:`, `arrow:`, `lineend:`,
  `linejoin:` and `linemitre:`, and the hand's, beside Giggly's options for the marks.
  """
  @spec geom_sketch_line(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_line(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_line(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_line(plot, %{}, options)

  def geom_sketch_line(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchLine}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_line/3")
  end

  @doc """
  Adds a layer of paths drawn by hand, one for each group through its rows in the order they
  come, as `Giggly.Plot.geom_path/3` draws them.

  It needs `:x` and `:y`, and takes the path's options, `arrow:`, `lineend:`, `linejoin:` and
  `linemitre:`, and the hand's, beside Giggly's options for the marks.
  """
  @spec geom_sketch_path(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_path(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_path(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_path(plot, %{}, options)

  def geom_sketch_path(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchPath}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_path/3")
  end

  @doc """
  Adds a layer of points drawn by hand, each a loop or two round its `x` and `y` as wide as
  `Giggly.Plot.geom_point/3` would draw it, never filled, half as rough as the other marks unless
  `roughness:` is given.

  It needs `:x` and `:y`, and takes the hand's options but `bowing:`, since its loops do not
  bow, beside Giggly's options for the marks.
  """
  @spec geom_sketch_point(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_point(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_point(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_point(plot, %{}, options)

  def geom_sketch_point(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchPoint}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_point/3")
  end

  @doc """
  Draws everything but the marks on cream paper: fainter grid lines, grey text and ticks, a bold
  title. With `rough_frame: true`, the panel's border, the ticks and a colour bar's frame are
  drawn by hand too.

  Given a plot, it replaces the plot's theme whole, as `Giggly.Plot.theme_bw/2` does; given its
  options alone, it returns the theme, to be kept and given to plots with `Giggly.Plot.theme/2`.
  It is `Giggly.Plot.theme_bw/2` at a base size of `base_size:`, with its settings laid over it,
  so a later `Giggly.Plot.theme/2` call is laid over it in turn.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchTheme.options())}

      iex> svg =
      ...>   %{"x" => [1, 2], "y" => [3, 4]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> GigSketch.theme_sketch()
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "fill: #FFFEF5"
      true
  """
  @spec theme_sketch(Plot.t() | keyword(), keyword()) :: Plot.t() | term()
  def theme_sketch(plot_or_options \\ [], options \\ [])

  def theme_sketch(%Plot{} = plot, options) when is_list(options),
    do: GigSketch.SketchTheme.theme(plot, options)

  def theme_sketch(options, []) when is_list(options),
    do: GigSketch.SketchTheme.theme(nil, options)

  # Bars stacked unless another position is given, as ggsketch stacks them.
  defp stacked(options), do: Keyword.put_new(options, :position, :stack)

  # A bar's `width:`, given for every bar, put in the layer's mapping, as a width a plugin's layer
  # takes; refused naming the function unless it is a number above 0.
  defp width(mapping, options, function) do
    case Keyword.pop(options, :width) do
      {nil, options} ->
        {mapping, options}

      {width, options} when is_number(width) and width > 0 ->
        {Map.put(mapping, :width, width), options}

      {width, _options} ->
        raise ArgumentError,
              "#{function} takes a width:, a number above 0, got: #{inspect(width)}"
    end
  end

  defp layer(plot, mapping, options, {stat, geom}, function),
    do: Plot.layer(plot, mapping, [stat: stat, geom: geom, function: function] ++ options)
end

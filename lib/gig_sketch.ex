defmodule GigSketch do
  @moduledoc """
  Hand-drawn layers and themes for Giggly: marks drawn as if by pen, their lines wobbling and
  bowing, drawn over more than once, and their fills hatched.

  Each `geom_sketch_*` function draws the marks of the `Giggly.Plot` function of the same name:
  bars and tiles (`geom_sketch_col/3`, `geom_sketch_histogram/3`, `geom_sketch_tile/3`,
  `geom_sketch_hex/3` and the rest), areas (`geom_sketch_area/3`, `geom_sketch_density/3`,
  `geom_sketch_violin/3`, `geom_sketch_contour_filled/3`), a map's features
  (`geom_sketch_sf/3`), lines (`geom_sketch_line/3`, `geom_sketch_step/3`,
  `geom_sketch_segment/3`, `geom_sketch_curve/3`, `geom_sketch_contour/3`), reference lines
  (`geom_sketch_abline/3`, `geom_sketch_hline/3`, `geom_sketch_vline/3`), points and dots as loops
  (`geom_sketch_point/3`, `geom_sketch_jitter/3`, `geom_sketch_dotplot/3`), circles and
  ellipses (`geom_sketch_circle/3`, `geom_sketch_ellipse/3`), marks round each group's points
  (`geom_sketch_mark_circle/3`, `geom_sketch_mark_ellipse/3`, `geom_sketch_mark_rect/3`,
  `geom_sketch_mark_hull/3`), labels that move apart, where the project lists gig_repel
  (`geom_sketch_text_repel/3`, `geom_sketch_label_repel/3`), and summaries
  (`geom_sketch_boxplot/3`, `geom_sketch_errorbar/3`, `geom_sketch_smooth/3`), and
  `annotate_sketch/3`, `annotate_sketch_underline/2` and `annotate_sketch_highlight/2` draw
  annotations by hand. Each adds a
  layer to a `Giggly.Plot`, through `Giggly.Plot.layer/3`, drawn as Giggly's own geom of that kind
  draws it and then by hand (a circle, an ellipse or a mark round a group, which Giggly draws none
  of, by hand alone), so it takes Giggly's own options for the marks (`fill:`, `alpha:`,
  `colour:`, `linewidth:`, `position:`), and `stat:`, a stat in place of its own, beside its own,
  checked as Giggly checks its own layers'. `theme_sketch/2` draws everything but the marks on
  cream paper, a dark ground or ruled paper, its frame by hand if asked;
  `element_sketch_line/1` and `element_sketch_rect/1` draw one line or rectangle of any theme by
  hand, and `element_sketch_paper/2` puts a paper behind its panels. `sketch_style/3` sets a
  paper, an ink and the groups' colours together, and `scale_color_sketch/2`, `scale_fill_sketch/2`
  and their continuous kin draw in ggsketch's colours.

  Each takes the options of the hand: `roughness:`, how far each stroke strays, 0 drawing it
  straight, which bars, rectangles, tiles, points, segments, spokes, circles and ellipses may map
  from the data instead (`scale_roughness_continuous/2`); `bowing:`, how far it bows out across
  its middle, times its roughness; `n_passes:`, how many strokes draw each line; and `seed:`, the
  seed the strokes are drawn from, so the same seed draws the same plot. Lines and paths (`geom_sketch_line/3`, `geom_sketch_path/3`,
  `geom_sketch_step/3`, `geom_sketch_segment/3`, `geom_sketch_spoke/3`,
  `geom_sketch_freqpoly/3`, `geom_sketch_function/3`, `geom_sketch_contour/3`,
  `geom_sketch_density_2d/3`, `geom_sketch_qq_line/3` and `geom_sketch_quantile/3`) take
  `medium:`, what they are drawn with, described at `geom_sketch_line/3`, or may map `medium` from
  the data (`scale_medium_discrete/2`); all of these but steps, segments, spokes and quantile lines
  may map `pressure` too, how hard they are pressed along their length
  (`scale_pressure_continuous/2`). Those that fill take the options of the fill: `fill_style:`, hatched
  (`:hachure`), cross-hatched (`:cross_hatch`), dashed (`:dashed`), dotted (`:dots`), zigzagged
  (`:zigzag`, the lines joined end to start, or `:zigzag_line`, one stroke there and back, either
  way joined only inside the mark), stippled (`:stipple`, dots at random, more the smaller the
  gap), shaded (`:pencil_shade`, loose strokes in two directions), scribbled (`:scribble`, one
  loose stroke there and back, joined only inside the mark), washed (`:watercolor`, six washes
  of the fill, smaller each time, and specks, whatever the hatching's options) or `:solid`;
  `hachure_angle:`, the hatching's angle in degrees; `hachure_gap:`, the gap between its lines in
  millimetres, or `:auto`; and `fill_weight:`, its lines' width in millimetres. Bars, histograms,
  rectangles and tiles take `corner_radius:` too, from 0, square, to 1: each corner a quarter of
  an ellipse that share of half the mark's width across and of half its height up, so 1 draws
  the mark as an ellipse; its legend keys stay square.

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
    components = {:identity, GigSketch.SketchBar}
    layer(plot, mapping, stacked(options), components, "GigSketch.geom_sketch_col/3")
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

  `medium:` is what each line is drawn with:

    * `:pen`, the default, `n_passes:` strokes `linewidth:` wide;
    * `:ink`, `:fountain_pen` and `:ballpoint`, one stroke, the first two wider in the middle than
      at the ends;
    * `:brush`, one stroke about three times as wide as the line in its middle, drawn out to
      nothing at its ends;
    * `:pencil`, `:charcoal`, `:pastel`, `:crayon` and `:chalk`, two or three faint strokes over
      one another, uneven along their edges, chalk's on a fainter dust;
    * `:marker` and `:highlighter`, wide, even and see-through, cut square at the ends;
    * `:spray`, a cloud of faint dots, thickest on the line, most of them within three widths of it.
      It is 220 dots to each inch of the line, each a circle in the SVG, some 25 KB an inch, so a
      long line that rises and falls may come to a megabyte or more.

  Each but the pen is as wide as its kind is times `linewidth:`, and as opaque as its kind is times
  `alpha:`. It takes no notice of `n_passes:`, nor of a line type's dashes. A line whose colour or
  width changes along it is drawn in pieces, each a stroke of its own. Mapped to a column, `medium`
  draws each group's line in a medium of its own (`scale_medium_discrete/2`), and `pressure` draws
  a line wider and narrower along its length (`scale_pressure_continuous/2`).

      iex> svg =
      ...>   %{"x" => [1, 2, 3], "y" => [3, 5, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_line(medium: :highlighter, colour: "gold", linewidth: 2)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "fill: #FFD700; fill-opacity: 0.12"
      true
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
  Adds a layer of circles drawn by hand, each its `r` from its `x` and `y` along each axis, in
  each axis's units, so a circle on axes of different scales is drawn as an ellipse; the axes
  cover each circle whole.

  It needs `:x`, `:y` and `:r`, and takes the hand's options but `bowing:`, since its loops do not
  bow, and the fill's, beside Giggly's options for the marks. A circle is drawn as an outline of
  loops, the theme's ink and 0.5 mm wide unless given, and filled only where `fill:` gives it a fill, by
  `fill_style:`; the outlines of a layer are as wide, and drawn in the same line type, as its
  first circle's.

      iex> frame =
      ...>   %{"x" => [2, 5], "y" => [3, 4], "r" => [1, 0.5]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, r: :r})
      ...>   |> GigSketch.geom_sketch_circle()
      ...>   |> Giggly.layer_data()
      iex> Giggly.DataFrame.pull(frame, :xmax)
      [3.0, 5.5]
  """
  @spec geom_sketch_circle(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_circle(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_circle(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_circle(plot, %{}, options)

  def geom_sketch_circle(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchCircle}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_circle/3")
  end

  @doc """
  Adds a layer of ellipses drawn by hand, each its `a` from its `x` along x and its `b` from its
  `y` along y, in each axis's units; the axes cover each ellipse whole.

  It needs `:x`, `:y`, `:a` and `:b`, and takes what `geom_sketch_circle/3` takes, drawing each
  ellipse as it draws a circle.

      iex> frame =
      ...>   %{"x" => [2], "y" => [3], "a" => [1.5], "b" => [0.5]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, a: :a, b: :b})
      ...>   |> GigSketch.geom_sketch_ellipse()
      ...>   |> Giggly.layer_data()
      iex> {Giggly.DataFrame.pull(frame, :xmin), Giggly.DataFrame.pull(frame, :ymin)}
      {[0.5], [2.5]}
  """
  @spec geom_sketch_ellipse(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_ellipse(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_ellipse(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_ellipse(plot, %{}, options)

  def geom_sketch_ellipse(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchEllipse}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_ellipse/3")
  end

  @doc """
  Adds a layer of arrows drawn by hand, each from its `x` and `y` to its `xend` and `yend`,
  bent by `curvature:`, its head at the end `ends:` names, and its `label`, where it has one, set
  at its tail, justified away from the arrow.

  It needs `:x`, `:y`, `:xend` and `:yend`, and takes `:label`, and the hand's options and its
  own, beside Giggly's options for the marks. Each arrow is drawn in its own colour, alpha and
  width, the theme's ink and 0.5 mm wide unless given, and always solid, though a mapped line type draws
  its legend key; its label in its colour and alpha, `size` and `family`. Its layer is drawn in no
  legend unless `show_legend:` says so.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchArrow.arrow_options())}

      iex> svg =
      ...>   %{"x" => [1], "y" => [1], "xend" => [4], "yend" => [3]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, xend: :xend, yend: :yend})
      ...>   |> GigSketch.geom_sketch_arrow(arrow_head: :dot, roughness: 0)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "<circle"
      true
  """
  @spec geom_sketch_arrow(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_arrow(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_arrow(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_arrow(plot, %{}, options)

  def geom_sketch_arrow(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchArrow}
    options = Keyword.put_new(options, :show_legend, false)
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_arrow/3")
  end

  @doc """
  Adds a layer of callouts drawn by hand, each its `label` in a box round its `x` and `y`,
  rounded by `corner_radius:`, with a leader from the box to its `xend` and `yend` where it has
  both, run as `leader:` says and headed as `arrow_head:` says.

  It needs `:x`, `:y` and `:label`, and takes `:xend` and `:yend`, and the hand's options and its
  own, beside Giggly's options for the marks. Each callout is drawn whole in turn, in its own
  colour, fill, alpha and width, the theme's ink, filled with its paper, black on white by default,
  and 0.5 mm wide unless given, its strokes
  bowed 0.6; its label in its colour and alpha, `size` and `family`. A row missing its place or
  its label draws nothing; one missing its colour draws its box's fill alone, and one missing its
  width its fill and label, with no leader or outline. Its layer is drawn in no legend unless
  `show_legend:` says so.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchCallout.callout_options())}

      iex> svg =
      ...>   %{"x" => [1], "y" => [3], "xend" => [3], "yend" => [1], "note" => ["look"]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, xend: :xend, yend: :yend, label: :note})
      ...>   |> GigSketch.geom_sketch_callout(fill: "lightyellow", leader: :curved)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "#FFFFE0"
      true
  """
  @spec geom_sketch_callout(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_callout(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_callout(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_callout(plot, %{}, options)

  def geom_sketch_callout(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchCallout}
    options = Keyword.put_new(options, :show_legend, false)
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_callout/3")
  end

  # Defined only where gig_repel, an optional dependency, is: it lays their labels out.
  if Code.ensure_loaded?(GigRepel) do
    @doc """
    Adds a layer of text whose labels move apart, each joined to its point by a leader drawn by
    hand: gig_repel's `GigRepel.geom_text_repel/3` lays the labels out, and the text itself is not
    sketched. Defined only where the project lists gig_repel among its dependencies.

    It needs `:x`, `:y` and `:label`, and takes Giggly's options for text, the hand's and those
    below. Its labels keep ggsketch's room round them, so most stand off from their points with a
    leader. Its text is the theme's ink and 3.88 mm high unless given. A row whose label is missing still has a
    point the labels keep off. Its layer is drawn in no legend unless `show_legend:` says so.

    Lengths in lines are lines of 14.4 points, whatever the text's size.

    ## Options

    #{NimbleOptions.docs(GigSketch.SketchTextRepel.options())}

        iex> svg =
        ...>   %{"x" => [1, 1], "y" => [1, 1], "name" => ["one", "two"]}
        ...>   |> Giggly.Plot.new(%{x: :x, y: :y, label: :name})
        ...>   |> GigSketch.geom_sketch_text_repel(min_segment_length: 0)
        ...>   |> Giggly.to_svg()
        ...>   |> IO.iodata_to_binary()
        iex> {svg =~ ">one</text>", svg =~ ">two</text>"}
        {true, true}
    """
    @spec geom_sketch_text_repel(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
    def geom_sketch_text_repel(plot, mapping_or_options \\ %{}, options \\ [])

    def geom_sketch_text_repel(%Plot{} = plot, options, []) when is_list(options),
      do: geom_sketch_text_repel(plot, %{}, options)

    def geom_sketch_text_repel(%Plot{} = plot, mapping, options)
        when is_map(mapping) and is_list(options) do
      components = {:identity, GigSketch.SketchTextRepel}
      options = Keyword.put_new(options, :show_legend, false)
      layer(plot, mapping, options, components, "GigSketch.geom_sketch_text_repel/3")
    end

    @doc """
    Adds a layer of labels whose boxes move apart, each box and the leader joining it to its point
    drawn by hand: gig_repel's `GigRepel.geom_label_repel/3` lays the labels out, and their text is
    not sketched. Defined only where the project lists gig_repel among its dependencies.

    It needs `:x`, `:y` and `:label`, and takes Giggly's options for labels, the hand's and those
    below. Its labels keep ggsketch's room round them, so most stand off from their points with a
    leader. Each is the theme's ink, on a box of its paper with a 0.4 mm outline, its text 3.88 mm high, unless
    given. A row whose label is missing still has a point the labels keep off. Its layer is drawn in
    no legend unless `show_legend:` says so.

    Lengths in lines are lines of 14.4 points, whatever the text's size, but for `label_padding:`,
    whose lines are the label's own.

    ## Options

    #{NimbleOptions.docs(GigSketch.SketchLabelRepel.options())}

        iex> svg =
        ...>   %{"x" => [1, 1], "y" => [1, 1], "name" => ["one", "two"]}
        ...>   |> Giggly.Plot.new(%{x: :x, y: :y, label: :name})
        ...>   |> GigSketch.geom_sketch_label_repel(fill: "lightyellow")
        ...>   |> Giggly.to_svg()
        ...>   |> IO.iodata_to_binary()
        iex> svg =~ "fill: #FFFFE0"
        true
    """
    @spec geom_sketch_label_repel(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
    def geom_sketch_label_repel(plot, mapping_or_options \\ %{}, options \\ [])

    def geom_sketch_label_repel(%Plot{} = plot, options, []) when is_list(options),
      do: geom_sketch_label_repel(plot, %{}, options)

    def geom_sketch_label_repel(%Plot{} = plot, mapping, options)
        when is_map(mapping) and is_list(options) do
      components = {:identity, GigSketch.SketchLabelRepel}
      options = Keyword.put_new(options, :show_legend, false)
      layer(plot, mapping, options, components, "GigSketch.geom_sketch_label_repel/3")
    end
  end

  @doc """
  Adds a layer of brackets drawn by hand, each across its `xmin` to its `xmax` at its `y`, a tip
  running down the page from each end, and its `label`, where it has one, set over its middle.

  It needs `:xmin`, `:xmax` and `:y`, and takes `:label`, and the hand's options and its own,
  beside Giggly's options for the marks. Its strokes are drawn at roughness 0.8, bowed 0.4, unless
  given. Each bracket is drawn in its own colour, alpha, width and line type, the theme's ink,
  0.5 mm wide and solid unless given; its label in its colour and alpha, `size` and `family`. A row missing
  its `xmin`, `xmax` or `y` draws nothing, and one missing its width or line type its label
  alone. Its layer is drawn in no legend unless `show_legend:` says so.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchBracket.bracket_options())}

      iex> svg =
      ...>   %{"from" => [1], "to" => [3], "y" => [5], "p" => ["p < 0.05"]}
      ...>   |> Giggly.Plot.new(%{xmin: :from, xmax: :to, y: :y, label: :p})
      ...>   |> GigSketch.geom_sketch_bracket(tip_length: 0.05)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "p &lt; 0.05"
      true
  """
  @spec geom_sketch_bracket(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_bracket(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_bracket(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_bracket(plot, %{}, options)

  def geom_sketch_bracket(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchBracket}
    options = Keyword.put_new(options, :show_legend, false)
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_bracket/3")
  end

  @doc """
  Adds a layer of circles drawn by hand, one round each group's points; the axes cover each circle
  whole.

  It needs `:x` and `:y`, and takes `expand:`, how much larger each circle is than the one that
  just holds its points' extent, `0.05` unless given, and the hand's and the fill's options, beside
  Giggly's options for the marks. Map `:color`, `:fill` or `:group` to say which points go
  together. A circle is drawn in its group's first row's looks, an outline in the theme's ink 0.5 mm wide unless
  given, and filled only where the row has a `fill`, by `fill_style:`.

  A circle is as wide as it is tall in the axes' units, so it is round only where both axes are
  scaled alike, as `Giggly.Plot.coord_fixed/2` scales them; `geom_sketch_mark_ellipse/3` follows
  each axis instead. A row missing its `x` or `y` is left out, and a group of one point has no
  circle.

      iex> frame =
      ...>   %{"x" => [3, 5, 4], "y" => [3, 3, 5]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_mark_circle(expand: 0)
      ...>   |> Giggly.layer_data()
      iex> frame |> Giggly.DataFrame.pull(:xmax) |> hd() |> Float.round(3)
      5.414
  """
  @spec geom_sketch_mark_circle(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_mark_circle(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_mark_circle(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_mark_circle(plot, %{}, options)

  def geom_sketch_mark_circle(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchMarkCircle}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_mark_circle/3")
  end

  @doc """
  Adds a layer of ellipses drawn by hand, one round each group's points, through the corners of
  their extent; the axes cover each ellipse whole.

  It needs and takes what `geom_sketch_mark_circle/3` does, drawing each ellipse as it draws a
  circle.

      iex> frame =
      ...>   %{"x" => [2, 7, 4], "y" => [3, 4, 3.8]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_mark_ellipse(expand: 0)
      ...>   |> Giggly.layer_data()
      iex> frame |> Giggly.DataFrame.pull(:ymax) |> hd() |> Float.round(3)
      4.207
  """
  @spec geom_sketch_mark_ellipse(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_mark_ellipse(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_mark_ellipse(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_mark_ellipse(plot, %{}, options)

  def geom_sketch_mark_ellipse(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchMarkEllipse}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_mark_ellipse/3")
  end

  @doc """
  Adds a layer of rectangles drawn by hand, one round each group's points; the axes cover each
  rectangle whole.

  It needs and takes what `geom_sketch_mark_circle/3` does, drawing each rectangle as it draws a
  circle.

      iex> frame =
      ...>   %{"x" => [2, 6, 4], "y" => [3, 5, 4]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_mark_rect(expand: 0.5)
      ...>   |> Giggly.layer_data()
      iex> {hd(Giggly.DataFrame.pull(frame, :xmin)), hd(Giggly.DataFrame.pull(frame, :xmax))}
      {1.0, 7.0}
  """
  @spec geom_sketch_mark_rect(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_mark_rect(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_mark_rect(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_mark_rect(plot, %{}, options)

  def geom_sketch_mark_rect(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchMarkRect}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_mark_rect/3")
  end

  @doc """
  Adds a layer of outlines drawn by hand, one round each group's outermost points, the group's
  convex hull.

  It needs and takes what `geom_sketch_mark_circle/3` does, drawing each hull as it draws a
  circle, `expand:` moving each corner that share farther from the corners' mean. The axes cover
  the points and not the outline, so a large `expand:` can take a corner past the panel's edge,
  where it is cut off. A group of fewer than three points has no hull.
  """
  @spec geom_sketch_mark_hull(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_mark_hull(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_mark_hull(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_mark_hull(plot, %{}, options)

  def geom_sketch_mark_hull(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchMarkHull}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_mark_hull/3")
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
  Adds a layer of areas drawn by hand, each group's from 0 up to its `y`, as
  `Giggly.Plot.geom_area/3` draws them.

  It needs `:x` and `:y`, beside the hand's and the fill's options and Giggly's options for the
  marks.
  """
  @spec geom_sketch_area(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_area(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_area(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_area(plot, %{}, options)

  def geom_sketch_area(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchArea}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_area/3")
  end

  @doc """
  Adds a layer of ribbons drawn by hand, each group's from its `ymin` to its `ymax`, as
  `Giggly.Plot.geom_ribbon/3` draws them.

  It needs `:x`, `:ymin` and `:ymax`, beside the hand's and the fill's options and Giggly's
  options for the marks.
  """
  @spec geom_sketch_ribbon(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_ribbon(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_ribbon(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_ribbon(plot, %{}, options)

  def geom_sketch_ribbon(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchRibbon}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_ribbon/3")
  end

  @doc """
  Adds a layer of densities drawn by hand, each group's density estimate along `x` as an area, as
  `Giggly.Plot.geom_density/3` draws them.

  It needs `:x`, and takes the density's options, beside the hand's and the fill's options and
  Giggly's options for the marks.
  """
  @spec geom_sketch_density(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_density(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_density(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_density(plot, %{}, options)

  def geom_sketch_density(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:density, GigSketch.SketchDensity}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_density/3")
  end

  @doc """
  Adds a layer of bars drawn by hand counting the rows in each bin of `x`, stacked unless another
  `position:` is given, as `Giggly.Plot.geom_histogram/3` draws them.

  It needs `:x`, and takes the binning's options, `bins:`, `binwidth:` and the rest, beside the
  hand's and the fill's options and Giggly's options for the marks.
  """
  @spec geom_sketch_histogram(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_histogram(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_histogram(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_histogram(plot, %{}, options)

  def geom_sketch_histogram(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:bin, GigSketch.SketchBar}

    layer(
      plot,
      mapping,
      Keyword.put_new(options, :position, :stack),
      components,
      "GigSketch.geom_sketch_histogram/3"
    )
  end

  @doc """
  Adds a layer of lines drawn by hand through the number of rows in each bin of `x`, as
  `Giggly.Plot.geom_freqpoly/3` draws them.

  It needs `:x`, and takes the binning's options but `pad:`, since it pads its bins whatever it
  is given, beside the hand's options and Giggly's options for the marks.
  """
  @spec geom_sketch_freqpoly(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_freqpoly(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_freqpoly(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_freqpoly(plot, %{}, options)

  def geom_sketch_freqpoly(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    function = "GigSketch.geom_sketch_freqpoly/3"

    if Keyword.has_key?(options, :pad),
      do:
        raise(
          ArgumentError,
          "#{function} pads its bins whatever it is given, so it takes no pad:"
        )

    # A bin of no rows at each end, so the line starts and ends at 0, as a frequency polygon's do.
    layer(plot, mapping, Keyword.put(options, :pad, true), {:bin, GigSketch.SketchPath}, function)
  end

  @doc """
  Adds a layer of stairs drawn by hand, each group's through its rows in order of `x`, as
  `Giggly.Plot.geom_step/3` draws them.

  It needs `:x` and `:y`, and takes `direction:`, beside the hand's options and Giggly's options
  for the marks.
  """
  @spec geom_sketch_step(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_step(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_step(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_step(plot, %{}, options)

  def geom_sketch_step(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchStep}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_step/3")
  end

  @doc """
  Adds a layer of segments drawn by hand, each row's from its `x` and `y` to its `xend` and
  `yend`, as `Giggly.Plot.geom_segment/3` draws them.

  It needs `:x`, `:y`, `:xend` and `:yend`, and takes `arrow:`, beside the hand's options and
  Giggly's options for the marks.
  """
  @spec geom_sketch_segment(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_segment(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_segment(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_segment(plot, %{}, options)

  def geom_sketch_segment(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchSegment}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_segment/3")
  end

  @doc """
  Adds a layer of curves drawn by hand, each row's from its `x` and `y` to its `xend` and `yend`,
  bending as `Giggly.Plot.geom_curve/3` bends them, worked out at the panel's size and then drawn
  by hand.

  It needs `:x`, `:y`, `:xend` and `:yend`, and takes `curvature:`, `angle:`, `ncp:` and
  `arrow:`, beside the hand's options and Giggly's options for the marks.
  """
  @spec geom_sketch_curve(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_curve(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_curve(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_curve(plot, %{}, options)

  def geom_sketch_curve(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchCurve}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_curve/3")
  end

  @doc """
  Adds a layer of spokes drawn by hand, each row's from its `x` and `y` in the direction of its
  `angle` for its `radius`, as `Giggly.Plot.geom_spoke/3` draws them.

  It needs `:x`, `:y`, `:angle` and `:radius`, beside the hand's options and Giggly's options for
  the marks.
  """
  @spec geom_sketch_spoke(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_spoke(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_spoke(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_spoke(plot, %{}, options)

  def geom_sketch_spoke(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchSpoke}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_spoke/3")
  end

  @doc """
  Adds a layer of rugs drawn by hand, a short line at the panel's edge for each row's `x` or `y`,
  as `Giggly.Plot.geom_rug/3` draws them.

  It needs `:x` or `:y`, and takes `sides:` and `length:`, beside the hand's options and Giggly's
  options for the marks.
  """
  @spec geom_sketch_rug(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_rug(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_rug(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_rug(plot, %{}, options)

  def geom_sketch_rug(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchRug}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_rug/3")
  end

  @doc """
  Adds a layer of smooths drawn by hand, each group's fitted curve and its band, as
  `Giggly.Plot.geom_smooth/3` draws them.

  It needs `:x` and `:y`, and takes the fit's options, `method:`, `se:` and the rest, beside the
  hand's and the fill's options and Giggly's options for the marks.
  """
  @spec geom_sketch_smooth(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_smooth(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_smooth(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_smooth(plot, %{}, options)

  def geom_sketch_smooth(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:smooth, GigSketch.SketchSmooth}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_smooth/3")
  end

  @doc """
  Adds a layer of quantile regression lines drawn by hand, as `Giggly.Plot.geom_quantile/3` draws
  them.

  It needs `:x` and `:y`, and takes `quantiles:`, beside the hand's options and Giggly's options
  for the marks.
  """
  @spec geom_sketch_quantile(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_quantile(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_quantile(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_quantile(plot, %{}, options)

  def geom_sketch_quantile(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:quantile, GigSketch.SketchQuantile}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_quantile/3")
  end

  @doc """
  Adds a layer of quantile-quantile points drawn by hand, each row's `sample` against the
  distribution's quantiles, as `Giggly.Plot.geom_qq/3` draws them.

  It needs `:sample`, and takes `distribution:`, beside the hand's options and Giggly's options
  for the marks.
  """
  @spec geom_sketch_qq(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_qq(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_qq(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_qq(plot, %{}, options)

  def geom_sketch_qq(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:qq, GigSketch.SketchPoint}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_qq/3")
  end

  @doc """
  Adds a layer of quantile-quantile lines drawn by hand, through each group's first and third
  quartiles, as `Giggly.Plot.geom_qq_line/3` draws them.

  It needs `:sample`, and takes `distribution:` and `line_p:`, beside the hand's options and
  Giggly's options for the marks.
  """
  @spec geom_sketch_qq_line(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_qq_line(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_qq_line(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_qq_line(plot, %{}, options)

  def geom_sketch_qq_line(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:qq_line, GigSketch.SketchQqLine}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_qq_line/3")
  end

  @doc """
  Adds a layer of a function of `x` drawn by hand, as `Giggly.Plot.geom_function/3` draws them.

  It takes `fun:`, the function, and `xlim:` and `n:`, beside the hand's options and Giggly's
  options for the marks.
  """
  @spec geom_sketch_function(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_function(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_function(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_function(plot, %{}, options)

  def geom_sketch_function(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:function, GigSketch.SketchPath}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_function/3")
  end

  @doc """
  Adds a layer of box plots drawn by hand, each group's quartiles, whiskers and outliers, dodged
  unless another `position:` is given, as `Giggly.Plot.geom_boxplot/3` draws them.

  It needs `:x` or `:y` and the other's groups, and takes the box plot's options, beside the
  hand's and the fill's options and Giggly's options for the marks.
  """
  @spec geom_sketch_boxplot(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_boxplot(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_boxplot(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_boxplot(plot, %{}, options)

  def geom_sketch_boxplot(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:boxplot, GigSketch.SketchBoxplot}

    layer(
      plot,
      mapping,
      Keyword.put_new(options, :position, :dodge2),
      components,
      "GigSketch.geom_sketch_boxplot/3"
    )
  end

  @doc """
  Adds a layer of crossbars drawn by hand, a box from each row's `ymin` to its `ymax` with a line
  at its `y`, as `Giggly.Plot.geom_crossbar/3` draws them, but half a unit wide unless `width:` is
  given.

  It needs `:x`, `:y`, `:ymin` and `:ymax`, beside the hand's and the fill's options and Giggly's
  options for the marks.
  """
  @spec geom_sketch_crossbar(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_crossbar(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_crossbar(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_crossbar(plot, %{}, options)

  def geom_sketch_crossbar(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    # Half a unit wide unless `width:` says otherwise, as ggsketch draws them.
    components = {:identity, GigSketch.SketchCrossbar}

    layer(
      plot,
      mapping,
      Keyword.put_new(options, :width, 0.5),
      components,
      "GigSketch.geom_sketch_crossbar/3"
    )
  end

  @doc """
  Adds a layer of error bars drawn by hand, from each row's `ymin` to its `ymax`, as
  `Giggly.Plot.geom_errorbar/3` draws them, but half a unit wide unless `width:` is given.

  It needs `:x`, `:ymin` and `:ymax`, beside the hand's options and Giggly's options for the marks.
  """
  @spec geom_sketch_errorbar(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_errorbar(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_errorbar(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_errorbar(plot, %{}, options)

  def geom_sketch_errorbar(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    # Half a unit wide unless `width:` says otherwise, as ggsketch draws them.
    components = {:identity, GigSketch.SketchErrorbar}

    layer(
      plot,
      mapping,
      Keyword.put_new(options, :width, 0.5),
      components,
      "GigSketch.geom_sketch_errorbar/3"
    )
  end

  @doc """
  Adds a layer of line ranges drawn by hand, a line from each row's `ymin` to its `ymax`, as
  `Giggly.Plot.geom_linerange/3` draws them.

  It needs `:x`, `:ymin` and `:ymax`, beside the hand's options and Giggly's options for the marks.
  """
  @spec geom_sketch_linerange(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_linerange(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_linerange(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_linerange(plot, %{}, options)

  def geom_sketch_linerange(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchLinerange}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_linerange/3")
  end

  @doc """
  Adds a layer of point ranges drawn by hand, a line from each row's `ymin` to its `ymax` and a
  point at its `y`, as `Giggly.Plot.geom_pointrange/3` draws them.

  It needs `:x`, `:y`, `:ymin` and `:ymax`, beside the hand's options and Giggly's options for the
  marks.
  """
  @spec geom_sketch_pointrange(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_pointrange(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_pointrange(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_pointrange(plot, %{}, options)

  def geom_sketch_pointrange(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchPointrange}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_pointrange/3")
  end

  @doc """
  Adds a layer of violins drawn by hand, each group's densities along `y`, dodged unless another
  `position:` is given, as `Giggly.Plot.geom_violin/3` draws them.

  It needs `:x` and `:y`, and takes the violin's options, beside the hand's and the fill's options
  and Giggly's options for the marks.
  """
  @spec geom_sketch_violin(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_violin(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_violin(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_violin(plot, %{}, options)

  def geom_sketch_violin(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:ydensity, GigSketch.SketchViolin}

    layer(
      plot,
      mapping,
      Keyword.put_new(options, :position, :dodge),
      components,
      "GigSketch.geom_sketch_violin/3"
    )
  end

  @doc """
  Adds a dot plot drawn by hand: the rows binned along `x`, or along `y` with `binaxis: :y`, and
  a stack of dots in each bin, one per row, as `Giggly.Plot.geom_dotplot/3` bins and stacks them,
  each dot a loop, the theme's ink unless coloured.

  It needs `:x`, and `:y` binned along y, and takes the dot plot's options (`binwidth:`,
  `method:`, `stackdir:`, `dotsize:` and the rest), beside the hand's options and Giggly's options
  for the marks.
  """
  @spec geom_sketch_dotplot(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_dotplot(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_dotplot(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_dotplot(plot, %{}, options)

  def geom_sketch_dotplot(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:bindot, GigSketch.SketchDotplot}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_dotplot/3")
  end

  @doc """
  Adds a layer of tiles drawn by hand, each centred on its row's `x` and `y`, as
  `Giggly.Plot.geom_tile/3` draws them.

  It needs `:x` and `:y`, and takes `width:` and `height:`, beside the hand's and the fill's
  options and Giggly's options for the marks.
  """
  @spec geom_sketch_tile(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_tile(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_tile(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_tile(plot, %{}, options)

  def geom_sketch_tile(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:identity, GigSketch.SketchTile}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_tile/3")
  end

  @doc """
  Adds a layer of tiles drawn by hand counting the rows in each rectangle of `x` and `y`, as
  `Giggly.Plot.geom_bin_2d/3` draws them.

  It needs `:x` and `:y`, and takes the binning's options, beside the hand's and the fill's
  options and Giggly's options for the marks.
  """
  @spec geom_sketch_bin_2d(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_bin_2d(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_bin_2d(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_bin_2d(plot, %{}, options)

  def geom_sketch_bin_2d(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:bin_2d, GigSketch.SketchTile}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_bin_2d/3")
  end

  @doc """
  Adds a layer of hexagons drawn by hand counting the rows in each, as `Giggly.Plot.geom_hex/3`
  draws them.

  It needs `:x` and `:y`, and takes the binning's options, beside the hand's and the fill's
  options and Giggly's options for the marks.
  """
  @spec geom_sketch_hex(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_hex(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_hex(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_hex(plot, %{}, options)

  def geom_sketch_hex(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:bin_hex, GigSketch.SketchHex}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_hex/3")
  end

  @doc """
  Adds a layer of contour lines drawn by hand through a surface's `z`, as
  `Giggly.Plot.geom_contour/3` draws them.

  It needs `:x`, `:y` and `:z`, and takes the contours' options, `bins:`, `binwidth:` and
  `breaks:`, beside the hand's options and Giggly's options for the marks.
  """
  @spec geom_sketch_contour(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_contour(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_contour(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_contour(plot, %{}, options)

  def geom_sketch_contour(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:contour, GigSketch.SketchContour}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_contour/3")
  end

  @doc """
  Adds a layer of the bands between a surface's contours, drawn by hand, solid unless
  `fill_style:` says otherwise, as `Giggly.Plot.geom_contour_filled/3` draws them.

  It needs `:x`, `:y` and `:z`, and takes the contours' options, beside the hand's and the fill's
  options and Giggly's options for the marks.
  """
  @spec geom_sketch_contour_filled(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_contour_filled(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_contour_filled(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_contour_filled(plot, %{}, options)

  def geom_sketch_contour_filled(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:contour_filled, GigSketch.SketchContourFilled}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_contour_filled/3")
  end

  @doc """
  Adds a layer of a map's features drawn by hand, as `Giggly.Plot.geom_sf/3` draws them: a
  polygon outlined by hand and hatched, its holes left clear, a line drawn by hand and a point as
  a loop, each from the table's `"geometry"` column unless a mapping maps another. It takes
  nothing from the plot's mapping unless given `inherit_aes: true`, as ggsketch's draws only its
  own, and draws the plot as a map in longitude and latitude where no coordinate function chooses
  another, as `Giggly.Plot.geom_sf/3` does.

  It takes the map's options, beside the hand's and the fill's options and Giggly's options for
  the marks.
  """
  @spec geom_sketch_sf(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_sf(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_sf(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_sf(plot, %{}, options)

  def geom_sketch_sf(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:sf, GigSketch.SketchSf}

    plot
    |> layer(
      mapping,
      Keyword.put_new(options, :inherit_aes, false),
      components,
      "GigSketch.geom_sketch_sf/3"
    )
    |> Plot.coord_sf(crs: 4326, default: true)
  end

  @doc """
  Adds a layer of contours drawn by hand through the 2D density of `x` and `y`, as
  `Giggly.Plot.geom_density_2d/3` draws them.

  It needs `:x` and `:y`, and takes the density's options, beside the hand's options and Giggly's
  options for the marks.
  """
  @spec geom_sketch_density_2d(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_density_2d(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_density_2d(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_density_2d(plot, %{}, options)

  def geom_sketch_density_2d(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:density_2d, GigSketch.SketchDensity2d}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_density_2d/3")
  end

  @doc """
  Adds a layer of the bands between the 2D density's contours, drawn by hand, solid unless
  `fill_style:` says otherwise, as `Giggly.Plot.geom_density_2d_filled/3` draws them.

  It needs `:x` and `:y`, and takes the density's options, beside the hand's and the fill's
  options and Giggly's options for the marks.
  """
  @spec geom_sketch_density_2d_filled(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_density_2d_filled(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_density_2d_filled(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_density_2d_filled(plot, %{}, options)

  def geom_sketch_density_2d_filled(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:density_2d_filled, GigSketch.SketchContourFilled}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_density_2d_filled/3")
  end

  @doc """
  Adds a layer of points drawn by hand counting the rows at each place, sized by the count, as
  `Giggly.Plot.geom_count/3` draws them.

  It needs `:x` and `:y`, beside the hand's options and Giggly's options for the marks.
  """
  @spec geom_sketch_count(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_count(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_count(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_count(plot, %{}, options)

  def geom_sketch_count(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    components = {:sum, GigSketch.SketchPoint}
    layer(plot, mapping, options, components, "GigSketch.geom_sketch_count/3")
  end

  @doc """
  Adds a layer of sloped reference lines drawn by hand, as `Giggly.Plot.geom_abline/3` draws them:
  each through its `intercept` at a `slope`, from `intercept:` and `slope:`, a number or a list of
  them, 0 and 1 where one is left out, or from a mapping of both.

  It takes the hand's options beside Giggly's options for the marks.

      iex> frame =
      ...>   %{"x" => [1, 2], "y" => [3, 4]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_abline(intercept: [1, 2])
      ...>   |> Giggly.layer_data()
      iex> Giggly.DataFrame.pull(frame, :slope)
      [1.0, 1.0]
  """
  @spec geom_sketch_abline(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_abline(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_abline(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_abline(plot, %{}, options)

  def geom_sketch_abline(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    places = [intercept: 0.0, slope: 1.0]
    function = "GigSketch.geom_sketch_abline/3"
    reference(plot, mapping, options, places, GigSketch.SketchAbline, function)
  end

  @doc """
  Adds a layer of level reference lines drawn by hand, as `Giggly.Plot.geom_hline/3` draws them:
  one at each of `yintercept:`, a number or a list of them, or at each row's mapped `yintercept`.

  It takes the hand's options beside Giggly's options for the marks.
  """
  @spec geom_sketch_hline(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_hline(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_hline(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_hline(plot, %{}, options)

  def geom_sketch_hline(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options),
      do:
        reference(
          plot,
          mapping,
          options,
          [yintercept: nil],
          GigSketch.SketchHline,
          "GigSketch.geom_sketch_hline/3"
        )

  @doc """
  Adds a layer of upright reference lines drawn by hand, as `Giggly.Plot.geom_vline/3` draws
  them: one at each of `xintercept:`, a number or a list of them, or at each row's mapped
  `xintercept`.

  It takes the hand's options beside Giggly's options for the marks.
  """
  @spec geom_sketch_vline(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_vline(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_vline(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_vline(plot, %{}, options)

  def geom_sketch_vline(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options),
      do:
        reference(
          plot,
          mapping,
          options,
          [xintercept: nil],
          GigSketch.SketchVline,
          "GigSketch.geom_sketch_vline/3"
        )

  @doc """
  Adds a layer of points drawn by hand, each moved a little at random from its place, as
  `Giggly.Plot.geom_jitter/3` moves them: up to `width:` either way along `x` and `height:` along
  `y`, 40% of the data's resolution unless given, or by `position:` in their place.

  It needs `:x` and `:y`, and takes the hand's options beside Giggly's options for the marks.
  """
  @spec geom_sketch_jitter(Plot.t(), mapping() | keyword(), keyword()) :: Plot.t()
  def geom_sketch_jitter(plot, mapping_or_options \\ %{}, options \\ [])

  def geom_sketch_jitter(%Plot{} = plot, options, []) when is_list(options),
    do: geom_sketch_jitter(plot, %{}, options)

  def geom_sketch_jitter(%Plot{} = plot, mapping, options)
      when is_map(mapping) and is_list(options) do
    function = "GigSketch.geom_sketch_jitter/3"
    {amounts, options} = Keyword.split(options, [:width, :height])

    position =
      case {Keyword.fetch(options, :position), amounts} do
        {:error, []} ->
          :jitter

        {:error, amounts} ->
          {:jitter, amounts}

        {{:ok, position}, []} ->
          position

        {{:ok, _position}, _amounts} ->
          raise ArgumentError,
                "#{function} takes position: or width: and height:, not both, since each says " <>
                  "how the points move"
      end

    layer(
      plot,
      mapping,
      Keyword.put(options, :position, position),
      {:identity, GigSketch.SketchPoint},
      function
    )
  end

  @doc """
  Gives the plot a continuous scale of `roughness`, replacing any it had: the marks of a layer
  whose mapping gives a column for `roughness` are each drawn as rough as their row's value, from
  the first of `range:` to the second, as far between them as the value is through the limits.

  Bars, histograms, rectangles, tiles, points, segments, spokes, circles and ellipses take a
  mapped `roughness`: `geom_sketch_col/3`, `geom_sketch_bar/3`, `geom_sketch_histogram/3`,
  `geom_sketch_rect/3`, `geom_sketch_tile/3`, `geom_sketch_bin_2d/3`, `geom_sketch_point/3`,
  `geom_sketch_jitter/3`, `geom_sketch_count/3`, `geom_sketch_qq/3`, `geom_sketch_segment/3`,
  `geom_sketch_spoke/3`, `geom_sketch_circle/3` and `geom_sketch_ellipse/3`. A plot that maps one
  takes this scale at its defaults unless given another. A layer given `roughness:` draws every
  mark so, whatever is mapped. Points counted by `geom_sketch_count/3` take what the count
  computes, `%{roughness: {:after_stat, [:n]}}`, and none of the table's columns.

      iex> svg =
      ...>   %{"x" => ["a", "b", "c"], "y" => [3, 5, 4], "doubt" => [1, 2, 9]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_col(%{roughness: :doubt})
      ...>   |> GigSketch.scale_roughness_continuous(range: {0, 2}, guide: :legend)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ ">doubt</text>"
      true

  It draws no legend unless `guide:` asks for one, each of whose keys is as rough as its value.
  It takes a column of numbers, dates or date-times; `Giggly.Plot.scale_discrete_manual/3` gives
  text its roughness by hand, and `Giggly.Plot.scale_continuous_identity/3` draws each number as
  the roughness it is. A mark whose value is missing or outside the limits is refused when the
  plot is drawn unless `na_value:` gives its roughness.

  ## Options

  #{NimbleOptions.docs(GigSketch.Roughness.scale_schema())}

  And every option of `Giggly.Plot.continuous_scale/3` but `palette:`, which `range:` gives:
  `name:`, `breaks:`, `labels:`, `limits:`, `transform:`, `na_value:`, `guide:`, `:none` unless
  given, and the rest.
  """
  @spec scale_roughness_continuous(Plot.t(), keyword()) :: Plot.t()
  def scale_roughness_continuous(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.Roughness.scale(options, "GigSketch.scale_roughness_continuous/2")
    Plot.continuous_scale(plot, :roughness, scale)
  end

  @doc """
  Gives the plot a continuous scale of `pressure`, replacing any it had: the lines of a layer whose
  mapping gives a column for `pressure` are pressed harder and lighter along their length, each as
  many times its width at a row as the row's value says, from the first of `range:` to the second,
  and changing evenly from one row to the next.

  Lines take a mapped `pressure` where their rows run along them: `geom_sketch_line/3`,
  `geom_sketch_path/3`, `geom_sketch_freqpoly/3`, `geom_sketch_function/3`,
  `geom_sketch_contour/3`, `geom_sketch_density_2d/3` and `geom_sketch_qq_line/3`. A plot that maps
  one takes this scale at its defaults unless given another. What a stat computes is mapped as
  ever: `%{pressure: {:after_stat, [:level]}}` presses each contour as hard as it is high.

      iex> svg =
      ...>   %{"x" => [1, 2, 3, 4], "y" => [3, 5, 2, 4], "speed" => [1, 6, 9, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_line(%{pressure: :speed}, linewidth: 2)
      ...>   |> GigSketch.scale_pressure_continuous(range: {0.5, 3}, guide: :legend)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ ">speed</text>"
      true

  A pressed line is drawn in its layer's `medium:`, whose own width the pressure multiplies, all
  but `:spray`, which it leaves as it is; the pen draws one ribbon for each of its `n_passes:`. It
  takes no notice of a line type's dashes. A row whose value is missing or outside the limits is
  passed over, the line changing evenly between the rows either side of it, unless `na_value:`
  gives its pressure, and a line with none at all is drawn as if none were mapped.

  It draws no legend unless `guide:` asks for one, each of whose keys is pressed as hard as its
  value. It takes a column of numbers, dates or date-times, and
  `Giggly.Plot.scale_continuous_identity/3` draws each number as the pressure it is.

  ## Options

  #{NimbleOptions.docs(GigSketch.Pressure.scale_schema())}

  And every option of `Giggly.Plot.continuous_scale/3` but `palette:`, which `range:` gives:
  `name:`, `breaks:`, `labels:`, `limits:`, `transform:`, `na_value:`, `guide:`, `:none` unless
  given, and the rest.
  """
  @spec scale_pressure_continuous(Plot.t(), keyword()) :: Plot.t()
  def scale_pressure_continuous(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.Pressure.scale(options, "GigSketch.scale_pressure_continuous/2")
    Plot.continuous_scale(plot, :pressure, scale)
  end

  @doc """
  Gives the plot a discrete scale of `medium`, replacing any it had: the lines of a layer whose
  mapping gives a column for `medium` are each drawn with the medium the scale hands their value,
  one of `media:` for each in order, as `geom_sketch_line/3` describes them. Its legend draws each
  key in its medium.

  The layers that take `medium:` take a mapped `medium`: `geom_sketch_line/3`,
  `geom_sketch_path/3`, `geom_sketch_step/3`, `geom_sketch_segment/3`, `geom_sketch_spoke/3`,
  `geom_sketch_freqpoly/3`, `geom_sketch_function/3`, `geom_sketch_contour/3`,
  `geom_sketch_density_2d/3`, `geom_sketch_qq_line/3` and `geom_sketch_quantile/3`. A plot that
  maps one takes this scale at its defaults unless given another. A mapped `medium` splits a
  layer's rows into lines as a mapped colour does; a line whose `medium` changes along it, its
  `group` mapped to something else, is drawn in its first row's. A layer given `medium:` draws
  every line so, whatever is mapped.

      iex> svg =
      ...>   %{"x" => [1, 2, 1, 2], "y" => [3, 5, 2, 4], "who" => ["Ada", "Ada", "Bo", "Bo"]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_line(%{medium: :who})
      ...>   |> GigSketch.scale_medium_discrete(media: [:ink, :highlighter])
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "fill-opacity: 0.12"
      true

  It takes a column of text, booleans or a factor of as many values as it has media, twelve
  unless given; more are refused when the plot is run. `Giggly.Plot.scale_discrete_manual/3` gives
  each value its medium by name, and `Giggly.Plot.scale_discrete_identity/3` draws a column of
  media's names as they are. A line whose value is missing or outside the limits is refused when
  the plot is drawn unless `na_value:` gives its medium.

  ## Options

  #{NimbleOptions.docs(GigSketch.MappedMedium.scale_schema())}

  And every option of `Giggly.Plot.discrete_scale/3` but `palette:`, which `media:` gives: `name:`,
  `breaks:`, `labels:`, `limits:`, `na_value:`, `guide:` and the rest.
  """
  @spec scale_medium_discrete(Plot.t(), keyword()) :: Plot.t()
  def scale_medium_discrete(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.MappedMedium.scale(options, "GigSketch.scale_medium_discrete/2")
    Plot.discrete_scale(plot, :medium, scale)
  end

  @annotation_geoms [
    point: GigSketch.SketchPoint,
    line: GigSketch.SketchLine,
    path: GigSketch.SketchPath,
    segment: GigSketch.SketchSegment,
    rect: GigSketch.SketchRect,
    polygon: GigSketch.SketchPolygon,
    circle: GigSketch.SketchCircle,
    ellipse: GigSketch.SketchEllipse,
    arrow: GigSketch.SketchArrow,
    callout: GigSketch.SketchCallout,
    bracket: GigSketch.SketchBracket
  ]

  @doc """
  The colours of `scale_color_sketch/2` and `scale_fill_sketch/2`, muted inks led by a pale blue:
  the first `count` of the eight, or, for more than eight, `count` colours blended through them.

      iex> GigSketch.sketch_palette(3)
      ["#7BAFD4", "#C8553D", "#88B398"]

  The scales take the eight alone; a plot of more groups takes more with
  `Giggly.Plot.scale_color_manual/2`:

      iex> plot =
      ...>   %{"x" => Enum.to_list(1..10), "kind" => Enum.map(1..10, &Integer.to_string/1)}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :x, colour: :kind})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> Giggly.Plot.scale_color_manual(values: GigSketch.sketch_palette(10))
      iex> plot |> Giggly.layer_data() |> Giggly.DataFrame.pull(:color) |> Enum.uniq() |> length()
      10
  """
  @spec sketch_palette(non_neg_integer()) :: [String.t()]
  def sketch_palette(count \\ 8) when is_integer(count) and count >= 0,
    do: GigSketch.SketchPalette.colors(count)

  @doc """
  Gives the plot a discrete colour scale of ggsketch's eight colours (`sketch_palette/1`), in order,
  replacing any colour scale it had.

      iex> plot =
      ...>   %{"x" => [1, 2, 3], "kind" => ["a", "b", "a"]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :x, colour: :kind})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> GigSketch.scale_color_sketch()
      iex> plot |> Giggly.layer_data() |> Giggly.DataFrame.pull(:color)
      ["#7BAFD4", "#C8553D", "#7BAFD4"]

  It takes every option of `Giggly.Plot.scale_color_discrete/2` but `palette:`. A mark whose value
  is missing is not drawn unless `na_value:` gives its colour. A column of numbers, or more than
  eight values, is refused when the plot is run.
  """
  @spec scale_color_sketch(Plot.t(), keyword()) :: Plot.t()
  def scale_color_sketch(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.SketchPalette.discrete(options, "GigSketch.scale_color_sketch/2")
    Plot.scale_color_discrete(plot, scale)
  end

  @doc """
  Gives the plot a discrete fill scale of ggsketch's eight colours, replacing any fill scale it had,
  as `scale_color_sketch/2` gives a colour scale: with every option of
  `Giggly.Plot.scale_fill_discrete/2` but `palette:`.

      iex> plot =
      ...>   %{"x" => ["a", "b"], "y" => [3, 5]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, fill: :x})
      ...>   |> GigSketch.geom_sketch_col()
      ...>   |> GigSketch.scale_fill_sketch()
      iex> plot |> Giggly.layer_data() |> Giggly.DataFrame.pull(:fill)
      ["#7BAFD4", "#C8553D"]
  """
  @spec scale_fill_sketch(Plot.t(), keyword()) :: Plot.t()
  def scale_fill_sketch(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.SketchPalette.discrete(options, "GigSketch.scale_fill_sketch/2")
    Plot.scale_fill_discrete(plot, scale)
  end

  @doc """
  Gives the plot a continuous colour scale, from a near white through a pale blue to a dark one,
  replacing any colour scale it had.

      iex> plot =
      ...>   %{"x" => [0, 5, 10]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :x, colour: :x})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> GigSketch.scale_color_sketch_c()
      iex> plot |> Giggly.layer_data() |> Giggly.DataFrame.pull(:color)
      ["#EAF3FA", "#7BAFD4", "#34536B"]

  It takes every option of `Giggly.Plot.scale_color_gradientn/2` but `colors:`. A column that is not
  numbers is refused when the plot is run.
  """
  @spec scale_color_sketch_c(Plot.t(), keyword()) :: Plot.t()
  def scale_color_sketch_c(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.SketchPalette.continuous(options, "GigSketch.scale_color_sketch_c/2")
    Plot.scale_color_gradientn(plot, scale)
  end

  @doc """
  Gives the plot a continuous fill scale, from a near white through a pale blue to a dark one,
  replacing any fill scale it had, as `scale_color_sketch_c/2` gives a colour scale: with every
  option of `Giggly.Plot.scale_fill_gradientn/2` but `colors:`.

      iex> plot =
      ...>   %{"x" => ["a", "b", "c"], "y" => [0, 5, 10]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, fill: :y})
      ...>   |> GigSketch.geom_sketch_col()
      ...>   |> GigSketch.scale_fill_sketch_c()
      iex> plot |> Giggly.layer_data() |> Giggly.DataFrame.pull(:fill)
      ["#EAF3FA", "#7BAFD4", "#34536B"]
  """
  @spec scale_fill_sketch_c(Plot.t(), keyword()) :: Plot.t()
  def scale_fill_sketch_c(%Plot{} = plot, options \\ []) when is_list(options) do
    scale = GigSketch.SketchPalette.continuous(options, "GigSketch.scale_fill_sketch_c/2")
    Plot.scale_fill_gradientn(plot, scale)
  end

  @doc """
  Adds an annotation drawn by hand: marks placed by values given here rather than by the plot's
  data, as `Giggly.Plot.annotate/3` places them, drawn by the sketched geom `geom` names:
  `:point`, `:line`, `:path`, `:segment`, `:rect`, `:polygon`, `:circle`, `:ellipse`, `:arrow`,
  `:callout` or `:bracket`, each drawn as its `geom_sketch_*` function draws it.

  Its positions, the `x` and `y` of points, lines, paths, polygons, circles and ellipses, a
  segment's and an arrow's `xend` and `yend` too, a callout's where it has a leader, a rectangle's `xmin`, `xmax`, `ymin` and `ymax`,
  a bracket's `xmin`, `xmax` and `y`, are each one value or a list, one per annotation, and so are
  a circle's radius `r`, an ellipse's radii `a` and `b`, an arrow's, a callout's and a bracket's
  `label`, and each look (`colour:`, `fill:`, `alpha:`, `linewidth:` and the rest);
  the hand's and the fill's options take one value. It takes nothing from the plot's mapping and
  is drawn in no legend.

      iex> svg =
      ...>   %{"x" => [1, 2, 3], "y" => [3, 5, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.annotate_sketch(:rect,
      ...>     xmin: 1.5,
      ...>     xmax: 2.5,
      ...>     ymin: 2,
      ...>     ymax: 4,
      ...>     fill: "gold",
      ...>     roughness: 0
      ...>   )
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "#FFD700"
      true
  """
  @spec annotate_sketch(Plot.t(), atom(), keyword()) :: Plot.t()
  def annotate_sketch(%Plot{} = plot, geom, options) when is_list(options) do
    function = "GigSketch.annotate_sketch/3"

    case Keyword.fetch(@annotation_geoms, geom) do
      {:ok, module} ->
        Plot.annotate(plot, module, [function: function] ++ options)

      :error ->
        names = Enum.map_join(@annotation_geoms, ", ", fn {name, _module} -> inspect(name) end)
        raise ArgumentError, "#{function} draws with #{names}, got: #{inspect(geom)}"
    end
  end

  @doc """
  Underlines by hand: a line from each `x` to its `xend` at its `y`, each one value or a list, one
  per underline, drawn in `strokes:` strokes, each a stroke of its own over the same place, so
  more strokes draw a heavier, looser line.

  It takes a segment's looks and options (`alpha:`, `linetype:`, `arrow:`, `lineend:`) beside its
  own, but no `yend:`, which is its `y`, and no `n_passes:`, as each stroke is drawn once.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchUnderline.options())}

      iex> plot =
      ...>   %{"x" => [1, 2, 3], "y" => [3, 5, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.annotate_sketch_underline(x: 1.5, xend: 2.5, y: 4.6, strokes: 2)
      iex> length(plot.reversed_layers)
      2
  """
  @spec annotate_sketch_underline(Plot.t(), keyword()) :: Plot.t()
  def annotate_sketch_underline(%Plot{} = plot, options) when is_list(options),
    do: GigSketch.SketchUnderline.annotate(plot, options)

  @doc """
  Highlights by hand: a stroke of a highlighter, wide and see-through, from each `x` and `y` to its
  `xend` and `yend`, each one value or a list, one per highlight. Left out, `xend:` is `x` and
  `yend:` is `y`, so a level highlight needs only `xend:`.

  It lies over the layers added before it; add it before a layer to draw it beneath. It takes a
  segment's looks and options (`alpha:`, `roughness:`, `bowing:`, `seed:`) beside its own, but no
  `medium:`, which is the highlighter.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchHighlight.options())}

      iex> svg =
      ...>   %{"x" => [1, 2, 3], "y" => [3, 5, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.annotate_sketch_highlight(x: 1.5, xend: 2.5, y: 4.6, linewidth: 2)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "fill: #F7E017; fill-opacity: 0.12"
      true
  """
  @spec annotate_sketch_highlight(Plot.t(), keyword()) :: Plot.t()
  def annotate_sketch_highlight(%Plot{} = plot, options) when is_list(options),
    do: GigSketch.SketchHighlight.annotate(plot, options)

  @doc """
  Draws everything but the marks on cream paper: fainter grid lines, grey text and ticks, a bold
  title. With `rough_frame: true`, the frame is drawn by hand too: the major grid lines, the panel's
  border, the ticks, the facets' strips and a colour bar's frame and ticks. `dark: true` draws it on
  a dark ground, and `paper:` on a ruled, dotted, blotched or plain paper; on a dark ground the marks
  given no colour are drawn in a pale one.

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

  @doc """
  Draws the plot in one of five styles, each a paper, the ink its marks are drawn in and the colours
  its groups are:

    * `:notebook`, ruled paper in the blue, black and red of a pen;
    * `:chalkboard`, a dark green board in pale chalks;
    * `:blueprint`, white and pale lines on blue;
    * `:field_notes`, brown paper in sepia and olive;
    * `:graphite`, plain cream paper in a pencil's greys.

  Given a plot, it replaces the plot's theme whole, as `theme_sketch/2` does; given the style and
  its options alone, it returns the theme, to be kept and given to plots with
  `Giggly.Plot.theme/2`. The colours are those of a column of text mapped to colour or fill, in
  order; a column of numbers keeps its gradient, and a colour or fill scale the plot is given
  draws in its own colours. More groups than the style has colours, five for `:blueprint` and
  `:graphite` and six for the rest, are refused when the plot is run; give such a plot a scale.

      iex> svg =
      ...>   %{"x" => ["a", "b", "c"], "y" => [3, 5, 2]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y, fill: :x})
      ...>   |> GigSketch.geom_sketch_col(fill_style: :solid)
      ...>   |> GigSketch.sketch_style(:chalkboard, rough_frame: true)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "fill: #FFD166"
      true

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchStyle.options())}
  """
  @spec sketch_style(Plot.t() | atom(), atom() | keyword(), keyword()) :: Plot.t() | term()
  def sketch_style(plot_or_style, style_or_options \\ [], options \\ [])

  def sketch_style(%Plot{} = plot, style, options) when is_atom(style) and is_list(options),
    do: GigSketch.SketchStyle.theme(plot, style, options)

  def sketch_style(style, options, []) when is_atom(style) and is_list(options),
    do: GigSketch.SketchStyle.theme(nil, style, options)

  @doc """
  A theme's line drawn by hand: what `Giggly.Plot.theme/2` takes for its grid lines, its ticks or its
  axes' lines, in any theme.

      line = GigSketch.element_sketch_line(color: "lightgray", seed: 7)
      Giggly.Plot.theme(plot, panel_grid_major: line, axis_ticks: line)

  Beside the options below it takes what a theme's line takes, `color:`, `linewidth:`, `linetype:`
  and `lineend:`, each the theme's own where it is left out; `Giggly.Plot.theme/2` checks them. It
  draws the line it is given to and those under it the theme leaves out, so the minor grid lines
  want one of their own where the theme sets them.

  Raises `NimbleOptions.ValidationError` for a value it cannot use, and `ArgumentError` for a
  `style:`, which the hand is.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchTheme.line_options())}

      iex> line = GigSketch.element_sketch_line(color: "lightgray")
      iex> svg =
      ...>   %{"x" => [1, 2], "y" => [3, 4]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> Giggly.Plot.theme(panel_grid_major: line)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "stroke: #D3D3D3"
      true
  """
  @spec element_sketch_line(keyword()) :: keyword()
  def element_sketch_line(options \\ []) when is_list(options),
    do: GigSketch.SketchTheme.line_element(options)

  @doc """
  A theme's rectangle with its outline drawn by hand round its fill: what `Giggly.Plot.theme/2` takes
  for a panel's border, a facet's strip or a background, in any theme.

      Giggly.Plot.theme(plot, strip_background: GigSketch.element_sketch_rect(fill: "white"))

  Beside the options below it takes what a theme's rectangle takes, `fill:`, `color:`,
  `linewidth:` and `linetype:`, each the theme's own where it is left out; `Giggly.Plot.theme/2`
  checks them.

  Raises `NimbleOptions.ValidationError` for a value it cannot use, and `ArgumentError` for a
  `style:`, which the hand is.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchTheme.rectangle_options())}

      iex> border = GigSketch.element_sketch_rect(fill: :none, color: "firebrick")
      iex> svg =
      ...>   %{"x" => [1, 2], "y" => [3, 4]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> Giggly.Plot.theme(panel_border: border)
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "stroke: #B22222"
      true
  """
  @spec element_sketch_rect(keyword()) :: keyword()
  def element_sketch_rect(options \\ []) when is_list(options),
    do: GigSketch.SketchTheme.rectangle_element(options)

  @doc """
  A paper behind a plot's panels: what `Giggly.Plot.theme/2` takes for their background, in any
  theme. The ruling keeps its spacing whatever the panel's size, and is cut to a round panel's
  outline.

      Giggly.Plot.theme(plot, panel_background: GigSketch.element_sketch_paper(:graph))

  The papers are `:notebook`, ruled lines and a margin; `:graph`, a green grid; `:dotted`, a grid
  of dots; `:aged`, brown and blotched; `:blueprint` and `:chalkboard`, dark and gridded; `:kraft`,
  plain brown; and `:none`, no background at all. `theme_sketch/2`'s `paper:` puts the whole plot on
  one, its text, grid and marks to match, where this changes the panels alone.

  Beside the options below it takes what a theme's rectangle takes, `fill:`, `color:`,
  `linewidth:` and `linetype:`; `fill:` is the paper's own ground where it is left out, and
  `Giggly.Plot.theme/2` checks them.

  Raises `ArgumentError` for a paper it does not have, and for a `style:`, which the paper is, and
  `NimbleOptions.ValidationError` for a `seed:` that is no integer.

  ## Options

  #{NimbleOptions.docs(GigSketch.SketchTheme.paper_options())}

      iex> svg =
      ...>   %{"x" => [1, 2], "y" => [3, 4]}
      ...>   |> Giggly.Plot.new(%{x: :x, y: :y})
      ...>   |> GigSketch.geom_sketch_point()
      ...>   |> Giggly.Plot.theme(panel_background: GigSketch.element_sketch_paper(:notebook))
      ...>   |> Giggly.to_svg()
      ...>   |> IO.iodata_to_binary()
      iex> svg =~ "stroke: #E2A9A9"
      true
  """
  @spec element_sketch_paper(atom(), keyword()) :: keyword()
  def element_sketch_paper(kind \\ :notebook, options \\ [])
      when is_atom(kind) and is_list(options),
      do: GigSketch.SketchTheme.paper_element(kind, options)

  # A layer of reference lines, which inherits the plot's mapping only where told to: from its own
  # table where the options give a line's place, a number or a list of them, a single one repeated
  # to the others' length and a place they leave out at its default, or where nothing is given
  # and every place has a default; from its mapping where the options give none. `places` names
  # each place and its default, `nil` for none.
  defp reference(plot, mapping, options, places, geom, function) do
    {given, options} = Keyword.split(options, Keyword.keys(places))
    defaults = Enum.reject(places, fn {_place, default} -> is_nil(default) end)
    options = Keyword.put_new(options, :inherit_aes, false)

    cond do
      given != [] and mapping != %{} ->
        raise ArgumentError,
              "#{function} draws the lines #{options_named(given)} gives, so it takes no " <>
                "mapping, got: #{inspect(mapping)}"

      given == [] and (mapping != %{} or length(defaults) < length(places)) ->
        layer(plot, mapping, options, {:identity, geom}, function)

      options[:inherit_aes] ->
        raise ArgumentError,
              "#{function} draws the lines #{options_named(Keyword.merge(defaults, given))} " <>
                "gives, so it takes nothing from the plot's mapping; leave out inherit_aes: true"

      true ->
        lines = Keyword.merge(defaults, given)
        options = [data: own_lines(lines, function)] ++ options
        own = Map.new(lines, fn {place, _value} -> {place, place} end)
        layer(plot, own, options, {:identity, geom}, function)
    end
  end

  # The lines' own table: each place's values, as floats where they are numbers, a single value
  # repeated to the others' length.
  defp own_lines(lines, function) do
    values = Map.new(lines, fn {place, value} -> {place, List.wrap(value)} end)

    counts =
      values
      |> Map.values()
      |> Enum.map(&length/1)
      |> Enum.uniq()
      |> Enum.reject(fn count -> count == 1 end)

    case counts do
      [_count, _other | _rest] ->
        described =
          Enum.map_join(lines, " and ", fn {place, _value} ->
            "#{inspect(place)} #{length(values[place])} values"
          end)

        raise ArgumentError,
              "#{function} gives #{described}; an option takes one value, or one per line, " <>
                "and these disagree on how many lines there are"

      counts ->
        rows = Enum.max([1 | counts])
        Map.new(values, fn {place, given} -> {Atom.to_string(place), repeated(given, rows)} end)
    end
  end

  # A place's values as floats where they are numbers, a single one repeated to `rows` lines.
  defp repeated([value], rows), do: List.duplicate(floated(value), rows)
  defp repeated(given, _rows), do: Enum.map(given, &floated/1)

  defp floated(value) when is_number(value), do: value * 1.0
  defp floated(value), do: value

  defp options_named(given),
    do: Enum.map_join(given, " and ", fn {place, _value} -> "#{place}:" end)

  # Bars stacked unless another position is given, as ggsketch stacks them.
  defp stacked(options), do: Keyword.put_new(options, :position, :stack)

  # The layer, through `Giggly.Plot.layer/3`: its stat the function's own unless `stat:` names
  # another, as each of ggsketch's layer functions takes `stat` with its own as the default.
  # A look of the hand's the call sets is unmapped, the plot's mapping of it too, as ggplot2 and
  # Giggly unmap a look of theirs, so it neither splits the layer's groups nor draws a legend.
  defp layer(plot, mapping, options, {stat, geom}, function) do
    options = Keyword.put_new(options, :stat, stat)

    set =
      options
      |> Keyword.take(mapped_looks(geom))
      |> Map.new(fn {look, _value} -> {look, :none} end)

    Plot.layer(plot, Map.merge(mapping, set), [geom: geom, function: function] ++ options)
  end

  # The hand's looks a geom's rows may map, for a geom that says it has any.
  defp mapped_looks(geom) do
    if Code.ensure_loaded?(geom) and function_exported?(geom, :mapped_looks, 0),
      do: geom.mapped_looks(),
      else: []
  end
end

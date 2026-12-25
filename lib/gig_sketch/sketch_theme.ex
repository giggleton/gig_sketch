defmodule GigSketch.SketchTheme do
  @moduledoc false

  # ggsketch's `theme_sketch()`, as running it shows it to differ from `theme_bw()` at its base
  # size: Giggly's `Giggly.Plot.theme_bw/2` at a base size of `base_size`, in `base_family`, with
  # its settings laid over it by `Giggly.Plot.theme/2`. Everything behind the marks is cream
  # paper, `#FFFEF5`, with no border round the plot or the legends' keys; the grid lines are fainter
  # and thinner, grey85 at 0.3 mm and grey92 at 0.2 mm; the panel's border and the ticks grey40, 0.8
  # mm and 0.4 mm wide; the tick labels and the legends' labels grey40, the tick labels at 0.8 of the
  # base size and the legends' labels at it; the axes' titles and the legends' titles grey20, the
  # axes' at the base size and the legends' centred as every title is; the plot's title bold and
  # grey20 at 1.2 times the base size, its subtitle grey40 at 0.9 of it, each 8 points above what
  # follows, and its caption grey40 at 0.7 of it. A setting given as `{:replace, ...}` drops what
  # `theme_bw/2` gave that element, as ggsketch's theme leaves it unset.
  #
  # With `rough_frame`, the frame is drawn by hand (`GigSketch.Sketch`) at `roughness`, from
  # `seed`: the ticks bowing as much as they are rough, the major grid lines 0.8 as rough and bowing
  # as much as the ticks, the minor ones left as they are; the panel's border, the facets' strips and
  # a colour bar's frame bowing 0.6 as much, as ggsketch bows them; a strip grey90 inside a grey40
  # outline 0.6 mm wide, a colour bar's frame grey40 and 0.6 mm wide, and its ticks paper-coloured
  # and 0.5 mm wide.
  #
  # `line_element/1` and `rectangle_element/1` are ggsketch's `element_sketch_line()` and
  # `element_sketch_rect()`, in Giggly's form of a theme's line and rectangle: the look given, as a
  # keyword list, its `style:` the sketch. What the look may hold is Giggly's to check, once
  # `Giggly.Plot.theme/2` is given it.
  #
  # A rectangle's fill is `:flat`, straight-edged under its outline, as ggsketch fills one.

  alias Giggly.Plot
  alias GigSketch.{Sketch, SketchGeom}

  # R's grey20, grey40, grey85, grey90 and grey92, and ggsketch's paper, as Giggly takes a colour,
  # by CSS.
  @grey20 "#333333"
  @grey40 "#666666"
  @grey85 "#D9D9D9"
  @grey90 "#E5E5E5"
  @grey92 "#EBEBEB"
  @paper "#FFFEF5"

  # How much less a rectangle's sides bow than a line, as ggsketch's frame bows them.
  @frame_bowing 0.6
  # How much less rough than the ticks the grid lines are, as ggsketch's frame draws them.
  @grid_roughness 0.8

  @doc false
  @spec options() :: keyword()
  def options do
    [
      base_size: [
        type: {:custom, GigSketch.SketchGeom, :validate_non_negative, []},
        default: 11,
        doc:
          "How big its text is, in points, 0 or more: every size, spacing and margin follows " <>
            "from it."
      ],
      base_family: [
        type: :string,
        default: "",
        doc: "The font its text is drawn in, by name; `\"\"`, the default sans-serif."
      ],
      rough_frame: [
        type: :boolean,
        default: false,
        doc:
          "Whether the major grid lines, the panel's border, the ticks, the facets' strips and a " <>
            "colour bar's frame and ticks are drawn by hand."
      ],
      roughness: [
        type: {:custom, GigSketch.SketchGeom, :validate_non_negative, []},
        default: 0.5,
        doc: "How rough the frame drawn by hand is, 0 or more: 0 draws it straight."
      ],
      seed: [
        type: :integer,
        default: 1,
        doc: "The seed the frame's strokes are drawn from: the same seed draws the same frame."
      ]
    ]
  end

  @doc false
  @spec line_options() :: keyword()
  def line_options, do: SketchGeom.hand_options(:stroked, [roughness: 0.5, bowing: 0.5], false)

  @doc false
  @spec rectangle_options() :: keyword()
  def rectangle_options,
    do: SketchGeom.hand_options(:stroked, [roughness: 0.6, bowing: 0.4], false)

  @doc false
  @spec line_element(keyword()) :: keyword()
  def line_element(options), do: element(options, line_options(), "element_sketch_line/1")

  @doc false
  @spec rectangle_element(keyword()) :: keyword()
  def rectangle_element(options),
    do: element(options, rectangle_options(), "element_sketch_rect/1")

  defp element(options, schema, function) do
    {hand, look} = Keyword.split(options, Keyword.keys(schema))

    if Keyword.has_key?(look, :style) do
      raise ArgumentError,
            "GigSketch.#{function} draws its element by hand, so it takes no style:, got: " <>
              inspect(look[:style])
    end

    sketch =
      hand
      |> NimbleOptions.validate!(schema)
      |> SketchGeom.sketch()

    Keyword.put(look, :style, %{sketch | fill_style: :flat})
  end

  @doc false
  @spec theme(Plot.t() | nil, keyword()) :: term()
  def theme(plot, options) do
    sketch = NimbleOptions.validate!(options, options())
    base = [base_size: sketch[:base_size], base_family: sketch[:base_family]]

    plot
    |> bw(base)
    |> Plot.theme(Keyword.merge(settings(sketch), frame(sketch)))
  end

  defp bw(nil, base), do: Plot.theme_bw(base)
  defp bw(plot, base), do: Plot.theme_bw(plot, base)

  defp settings(sketch) do
    size = sketch[:base_size]
    below = [bottom: {8, :pt}]

    [
      axis_title: [color: @grey20, size: size],
      axis_text: [color: @grey40, size: 0.8 * size],
      axis_ticks: [color: @grey40, linewidth: 0.4],
      legend_background: [fill: @paper],
      legend_key: [fill: @paper, color: :none],
      legend_text: {:replace, [color: @grey40]},
      legend_title: {:replace, [color: @grey20]},
      panel_background: [fill: @paper],
      panel_border: [fill: :none, color: @grey40, linewidth: 0.8],
      panel_grid_major: [color: @grey85, linewidth: 0.3],
      panel_grid_minor: [color: @grey92, linewidth: 0.2],
      plot_background: [fill: @paper, color: :none],
      plot_title:
        {:replace, [face: :bold, color: @grey20, size: 1.2 * size, hjust: 0, margin: below]},
      plot_subtitle: {:replace, [color: @grey40, size: 0.9 * size, hjust: 0, margin: below]},
      plot_caption: {:replace, [color: @grey40, size: 0.7 * size, hjust: 1]}
    ]
  end

  # The frame drawn by hand, where `rough_frame` asks for it, its settings replacing the plain
  # frame's.
  defp frame(sketch) do
    if sketch[:rough_frame], do: rough_frame(sketch), else: []
  end

  defp rough_frame(sketch) do
    roughness = sketch[:roughness]
    line = %Sketch{roughness: roughness, bowing: roughness, seed: sketch[:seed]}
    grid = %Sketch{line | roughness: @grid_roughness * roughness}
    rectangle = %Sketch{line | bowing: @frame_bowing * roughness, fill_style: :flat}

    [
      axis_ticks: [color: @grey40, linewidth: 0.4, style: line],
      panel_border: [fill: :none, color: @grey40, linewidth: 0.8, style: rectangle],
      panel_grid_major: [color: @grey85, linewidth: 0.3, style: grid],
      strip_background: [fill: @grey90, color: @grey40, linewidth: 0.6, style: rectangle],
      legend_frame: [color: @grey40, linewidth: 0.6, style: rectangle],
      legend_ticks: [color: @paper, linewidth: 0.5, style: line]
    ]
  end
end

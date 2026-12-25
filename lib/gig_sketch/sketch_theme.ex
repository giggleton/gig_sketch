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
  # With `dark` the ground is near black and everything on it pale; with `paper`, it is the paper's
  # (`GigSketch.SketchPaper`), the panels ruled and the legends' keys clear, and a dark paper's text
  # and ticks its own ink's. Three things ggsketch gets wrong are put right: a paper with a frame
  # drawn by hand, which stops it with an error; `dark` on a pale paper, whose pale text and lines
  # do not show; and the near-black text of a dark strip drawn by hand. A dark ground also sets the
  # marks' ink and paper (`Giggly.Plot.theme/2`'s `geom:`), which ggsketch leaves black on it.
  #
  # `line_element/1` and `rectangle_element/1` are ggsketch's `element_sketch_line()` and
  # `element_sketch_rect()`, in Giggly's form of a theme's line and rectangle: the look given, as a
  # keyword list, its `style:` the sketch. What the look may hold is Giggly's to check, once
  # `Giggly.Plot.theme/2` is given it.
  #
  # A rectangle's fill is `:flat`, straight-edged under its outline, as ggsketch fills one.

  alias Giggly.Plot
  alias GigSketch.{Sketch, SketchGeom, SketchPaper}

  # R's grey10, grey20, grey40, grey85, grey90 and grey92, and ggsketch's paper, as Giggly takes a
  # colour, by CSS.
  @grey10 "#1A1A1A"
  @grey20 "#333333"
  @grey40 "#666666"
  @grey85 "#D9D9D9"
  @grey90 "#E5E5E5"
  @grey92 "#EBEBEB"
  @cream "#FFFEF5"

  # What a plot is drawn in on cream paper and, with `dark`, on a dark ground: `line` the panels'
  # borders and the strips' outlines, `ink` the unmapped marks, `:none` for the theme's own black.
  @light %{
    ground: @cream,
    ink: :none,
    title: @grey20,
    text: @grey40,
    line: @grey40,
    ticks: @grey40,
    grid: @grey85,
    minor_grid: @grey92,
    strip: @grey90,
    strip_text: @grey10
  }
  @dark %{
    ground: "#1E1E24",
    ink: "#E8E6DF",
    title: "#E8E6DF",
    text: "#B8B6AF",
    line: "#9A9AA2",
    ticks: "#9A9AA2",
    grid: "#3A3A44",
    minor_grid: "#2C2C34",
    strip: "#2C2C34",
    strip_text: "#E8E6DF"
  }

  # The grid on a paper with no lines of its own, R's grey20 at an opacity of 0.12, and the
  # opacity of a dark paper's ink in its small text, 0.72, and its ticks, 0.5, as hex digits.
  @paper_grid @grey20 <> "1F"
  @faded_text "B8"
  @faded_ticks "80"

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
      dark: [
        type: :boolean,
        default: false,
        doc:
          "Whether it is drawn on a dark ground in pale text and lines, the marks given no colour " <>
            "pale too. On a pale `paper:` it changes nothing; on a dark one, only the panel's " <>
            "border and the frame drawn by hand."
      ],
      paper: [
        type: {:in, [:none | SketchPaper.kinds()]},
        default: :none,
        doc:
          "What it is drawn on: `:notebook`, `:graph`, `:dotted`, `:aged`, `:blueprint`, " <>
            "`:chalkboard` or `:kraft`, as `GigSketch.element_sketch_paper/2` draws them, or " <>
            "`:none`, plain cream. A ruled paper's lines replace the grid's, and the marks given " <>
            "no colour are pale on `:blueprint` and `:chalkboard`."
      ],
      roughness: [
        type: {:custom, GigSketch.SketchGeom, :validate_non_negative, []},
        default: 0.5,
        doc: "How rough the frame drawn by hand is, 0 or more: 0 draws it straight."
      ],
      seed: [
        type: :integer,
        default: 1,
        doc:
          "The seed the frame's strokes and an aged paper's blotches are drawn from: the same " <>
            "seed draws the same theme."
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
  @spec paper_options() :: keyword()
  def paper_options do
    [
      seed: [
        type: :integer,
        default: 1,
        doc:
          "The seed an aged paper's blotches are placed from: the same seed blotches it the " <>
            "same way."
      ]
    ]
  end

  @doc false
  @spec line_element(keyword()) :: keyword()
  def line_element(options), do: element(options, line_options(), "element_sketch_line/1")

  @doc false
  @spec rectangle_element(keyword()) :: keyword()
  def rectangle_element(options),
    do: element(options, rectangle_options(), "element_sketch_rect/1")

  # A paper's rectangle, its ground the fill unless the look gives one; no paper is no rectangle.
  @doc false
  @spec paper_element(atom(), keyword()) :: keyword()
  def paper_element(kind, options) do
    {given, look} = split(options, paper_options(), "element_sketch_paper/2")
    [seed: seed] = NimbleOptions.validate!(given, paper_options())

    cond do
      kind == :none ->
        Keyword.merge([fill: :none, color: :none], look)

      kind in SketchPaper.kinds() ->
        [fill: SketchPaper.ground(kind), color: :none]
        |> Keyword.merge(look)
        |> Keyword.put(:style, %SketchPaper{kind: kind, seed: seed})

      true ->
        raise ArgumentError,
              "GigSketch.element_sketch_paper/2 draws one of the papers " <>
                "#{inspect([:none | SketchPaper.kinds()])}, got: #{inspect(kind)}"
    end
  end

  # The options `schema` names, and the element's look: the rest, which `style:` is no part of.
  defp split(options, schema, function) do
    {given, look} = Keyword.split(options, Keyword.keys(schema))

    if Keyword.has_key?(look, :style) do
      raise ArgumentError,
            "GigSketch.#{function} draws its element in a style of its own, so it takes no " <>
              "style:, got: #{inspect(look[:style])}"
    end

    {given, look}
  end

  defp element(options, schema, function) do
    {hand, look} = split(options, schema, function)

    sketch =
      hand
      |> NimbleOptions.validate!(schema)
      |> SketchGeom.sketch()

    Keyword.put(look, :style, %{sketch | fill_style: :flat})
  end

  @doc false
  @spec theme(Plot.t() | nil, keyword()) :: term()
  def theme(plot, options) do
    sketch =
      options
      |> NimbleOptions.validate!(options())
      |> Map.new()

    colors = colors(sketch)

    settings =
      sketch
      |> settings(colors)
      |> Keyword.merge(frame(sketch, colors))
      |> Keyword.merge(paper(sketch))
      |> Keyword.merge(marks(colors))

    plot
    |> bw(base_size: sketch.base_size, base_family: sketch.base_family)
    |> Plot.theme(settings)
  end

  defp bw(nil, base), do: Plot.theme_bw(base)
  defp bw(plot, base), do: Plot.theme_bw(plot, base)

  # The colours a plot is drawn in: cream paper or a dark ground, and over them a paper's own. A
  # pale paper is a pale ground, so `dark` changes nothing on one.
  defp colors(%{paper: :none, dark: false}), do: @light
  defp colors(%{paper: :none, dark: true}), do: @dark

  defp colors(%{paper: paper, dark: dark}) do
    ground = SketchPaper.ground(paper)

    case SketchPaper.ink(paper) do
      :none ->
        %{@light | ground: ground, grid: @paper_grid}

      ink ->
        frame = if dark, do: @dark, else: @light

        %{
          frame
          | ground: ground,
            ink: ink,
            title: ink,
            text: ink <> @faded_text,
            ticks: ink <> @faded_ticks
        }
    end
  end

  defp settings(sketch, colors) do
    size = sketch.base_size
    below = [bottom: {8, :pt}]

    [
      axis_title: [color: colors.title, size: size],
      axis_text: [color: colors.text, size: 0.8 * size],
      axis_ticks: [color: colors.ticks, linewidth: 0.4],
      legend_background: [fill: colors.ground],
      legend_key: [fill: colors.ground, color: :none],
      legend_text: {:replace, [color: colors.text]},
      legend_title: {:replace, [color: colors.title]},
      panel_background: [fill: colors.ground],
      panel_border: [fill: :none, color: colors.line, linewidth: 0.8],
      panel_grid_major: [color: colors.grid, linewidth: 0.3],
      panel_grid_minor: [color: colors.minor_grid, linewidth: 0.2],
      plot_background: [fill: colors.ground, color: :none],
      plot_title:
        {:replace, [face: :bold, color: colors.title, size: 1.2 * size, hjust: 0, margin: below]},
      plot_subtitle: {:replace, [color: colors.text, size: 0.9 * size, hjust: 0, margin: below]},
      plot_caption: {:replace, [color: colors.text, size: 0.7 * size, hjust: 1]}
    ]
  end

  # What unmapped marks are drawn in on a dark ground; a pale one leaves the theme's black on white.
  defp marks(%{ink: :none}), do: []
  defp marks(%{ink: ink, ground: ground}), do: [geom: [ink: ink, paper: ground]]

  # The frame drawn by hand, where `rough_frame` asks for it, its settings replacing the plain
  # frame's.
  defp frame(%{rough_frame: false}, _colors), do: []

  defp frame(%{roughness: roughness} = sketch, colors) do
    line = %Sketch{roughness: roughness, bowing: roughness, seed: sketch.seed}
    grid = %Sketch{line | roughness: @grid_roughness * roughness}
    rectangle = %Sketch{line | bowing: @frame_bowing * roughness, fill_style: :flat}

    [
      axis_ticks: [color: colors.ticks, linewidth: 0.4, style: line],
      panel_border: [fill: :none, color: colors.line, linewidth: 0.8, style: rectangle],
      panel_grid_major: [color: colors.grid, linewidth: 0.3, style: grid],
      strip_background: [
        fill: colors.strip,
        color: colors.line,
        linewidth: 0.6,
        style: rectangle
      ],
      strip_text: [color: colors.strip_text],
      legend_frame: [color: colors.line, linewidth: 0.6, style: rectangle],
      legend_ticks: [color: colors.ground, linewidth: 0.5, style: line]
    ]
  end

  # What a paper lays over the rest: itself behind the panels, showing through the legends' keys,
  # and its own lines in the grid's place, or, where it has none, a faint major grid.
  defp paper(%{paper: :none}), do: []

  defp paper(%{paper: kind} = sketch) do
    major_grid = if SketchPaper.ruled?(kind), do: [panel_grid_major: :none], else: []

    Keyword.merge(major_grid,
      panel_background: paper_element(kind, seed: sketch.seed),
      legend_key: [fill: :none, color: :none],
      panel_grid_minor: :none
    )
  end
end

defmodule GigSketch.SketchUnderline do
  @moduledoc false

  # ggsketch's `annotate_sketch_underline()`, as running it shows it: one annotation of sketched
  # segments (`GigSketch.SketchSegment`) for each stroke, each from its `x` to its `xend` at its
  # `y`, drawn once (`n_passes: 1`), in R's grey15 at 0.7 mm, roughness 1.6 and bowing 0.4 unless
  # given, the strokes seeded 17 apart, the first 17 past `seed`, so they stray differently over
  # the same place. Every other option is handed to the segments, as R hands its `...`.

  alias Giggly.Plot

  @function "GigSketch.annotate_sketch_underline/2"

  # R's grey15, as Giggly takes a colour, by CSS.
  @grey15 "#262626"

  # How far apart the strokes' seeds are, as ggsketch offsets them.
  @seed_step 17

  @doc false
  @spec options() :: keyword()
  def options do
    [
      strokes: [
        type: :pos_integer,
        default: 1,
        doc: "How many strokes draw each underline, each over the same place."
      ],
      colour: [
        type: :any,
        default: @grey15,
        doc: "The underline's colour, R's grey15 unless given, `color:` too."
      ],
      linewidth: [type: :any, default: 0.7, doc: "Each stroke's width, in millimetres."],
      roughness: [
        type: :any,
        default: 1.6,
        doc: "How far each stroke strays, 0 drawing it straight."
      ],
      bowing: [
        type: :any,
        default: 0.4,
        doc: "How far each stroke bows out, times its roughness."
      ],
      seed: [
        type: :integer,
        default: 1,
        doc:
          "The seed the strokes are drawn from, each stroke's #{@seed_step} past the one before."
      ]
    ]
  end

  @doc false
  @spec annotate(Plot.t(), keyword()) :: Plot.t()
  def annotate(%Plot{} = plot, options) do
    refuse(options, :yend, "draws each underline along its y, so it takes no yend:")
    refuse(options, :n_passes, "draws each stroke once, so it takes no n_passes:")

    # A segment needs only one of its ends, so the underline's end, never its height, is checked
    # here, as R's `annotate_sketch_underline()` needs `xend`.
    unless Keyword.has_key?(options, :xend),
      do: raise(ArgumentError, "#{@function} needs xend:, where each underline ends")

    {own, others} = Keyword.split(options, [:strokes, :seed])
    own = NimbleOptions.validate!(own, Keyword.take(options(), [:strokes, :seed]))

    others =
      others
      |> put_colour()
      |> put_defaults([:linewidth, :roughness, :bowing])
      |> put_ends()

    Enum.reduce(1..own[:strokes], plot, fn stroke, annotated ->
      seed = own[:seed] + @seed_step * stroke

      Plot.annotate(
        annotated,
        GigSketch.SketchSegment,
        [function: @function, n_passes: 1, seed: seed] ++ others
      )
    end)
  end

  defp refuse(options, key, reason) do
    if Keyword.has_key?(options, key), do: raise(ArgumentError, "#{@function} #{reason}")
  end

  # R's grey15 unless a colour is given, by either spelling.
  defp put_colour(options) do
    if Keyword.has_key?(options, :colour) or Keyword.has_key?(options, :color),
      do: options,
      else: Keyword.put(options, :colour, @grey15)
  end

  # The schema's default of each of `keys` not given, so the defaults the docs show are those drawn.
  defp put_defaults(options, keys) do
    Enum.reduce(keys, options, fn key, given ->
      Keyword.put_new(given, key, Keyword.fetch!(options()[key], :default))
    end)
  end

  # Each underline's end at its own height, where a height is given.
  defp put_ends(options) do
    case Keyword.fetch(options, :y) do
      {:ok, heights} -> Keyword.put(options, :yend, heights)
      :error -> options
    end
  end
end

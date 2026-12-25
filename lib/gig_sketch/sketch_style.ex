defmodule GigSketch.SketchStyle do
  @moduledoc false

  # ggsketch's `sketch_style()`: a paper, the ink its unmapped marks are drawn in and the colours
  # its groups are, as running it shows them.
  #
  # Each is one theme, `GigSketch.SketchTheme`'s on the style's paper with the style's ink for the
  # marks (`Giggly.Plot.theme/2`'s `geom:`) and its colours for the discrete colour and fill scales
  # (`palette_color_discrete:`, which the fill takes too). ggsketch adds the colours as two scales
  # instead, so a column of numbers stops it with an error unless `palette = FALSE`; a theme's
  # palette leaves such a column its gradient and gives way to any scale the plot is given, so there
  # is no such option here. More groups than a style has colours are refused, as any list's are.

  alias Giggly.Plot
  alias GigSketch.SketchTheme

  @styles [
    notebook: %{
      paper: :notebook,
      ink: "#2B2B2B",
      palette: ["#1D3F8F", "#2B2B2B", "#C0392B", "#1E7D32", "#6A3D9A", "#B15928"]
    },
    chalkboard: %{
      paper: :chalkboard,
      ink: "#F5F5EF",
      palette: ["#F5F5EF", "#FFD166", "#A8DADC", "#F4A3B5", "#B8E0A0", "#E0C3FC"]
    },
    blueprint: %{
      paper: :blueprint,
      ink: "#EEF4F8",
      palette: ["#EEF4F8", "#9FD0E8", "#FFD166", "#F4A3B5", "#B8E0A0"]
    },
    field_notes: %{
      paper: :kraft,
      ink: "#4A3728",
      palette: ["#4A3728", "#8C3B2E", "#4D5D43", "#7A5C3D", "#3F5566", "#9C7A2F"]
    },
    graphite: %{
      paper: :none,
      ink: "#3A3A3A",
      palette: ["#3A3A3A", "#6F6F6F", "#545454", "#8F8F8F", "#262626"]
    }
  ]

  # The options `sketch_style/3` takes: the theme's, but the paper, which is the style's.
  @doc false
  @spec options() :: keyword()
  def options, do: Keyword.delete(SketchTheme.options(), :paper)

  # The style over the plot's theme, or, given `nil`, the style's theme alone.
  @doc false
  @spec theme(Plot.t() | nil, atom(), keyword()) :: term()
  def theme(plot, name, options) do
    style = style(name)
    validated = NimbleOptions.validate!(options, options())

    plot
    |> SketchTheme.theme(Keyword.put(validated, :paper, style.paper))
    |> Plot.theme(geom: [ink: style.ink], palette_color_discrete: style.palette)
  end

  defp style(name) do
    case Keyword.fetch(@styles, name) do
      {:ok, style} ->
        style

      :error ->
        raise ArgumentError,
              "GigSketch.sketch_style/3 draws in one of the styles " <>
                "#{inspect(Keyword.keys(@styles))}, got: #{inspect(name)}"
    end
  end
end

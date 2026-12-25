defmodule GigSketch.SketchPalette do
  @moduledoc false

  # ggsketch's colours, as running its `sketch_palette()` and its colour scales shows them: eight for
  # a discrete scale, handed out in order, and a gradient through three for a continuous one.
  #
  # Past eight, `colors/1` spaces its colours evenly along a gradient through the eight, blended in
  # CIE L*a*b* (`Scales.Palette`), within 1 in 255 of ggsketch's in each of red, green and blue. A
  # scale takes the eight alone, so Giggly refuses a ninth value, as it does for any list of colours;
  # ggsketch's blends all of them anew. Its discrete scales leave a missing value undrawn, as
  # ggsketch's do, and its continuous ones draw it grey, both unless `na_value:` says otherwise.

  alias Scales.Palette

  @colors ["#7BAFD4", "#C8553D", "#88B398", "#9B6FB0", "#E0A458", "#5C6B73", "#B05C7A", "#4E8C7D"]
  @gradient ["#EAF3FA", "#7BAFD4", "#34536B"]

  # The first `count` of the eight, or, past them, `count` blended through them.
  @doc false
  @spec colors(non_neg_integer()) :: [String.t()]
  def colors(count) when count <= length(@colors), do: Enum.take(@colors, count)
  def colors(count), do: Palette.discrete({:gradient, @colors}, count)

  # What `Giggly.Plot.scale_color_discrete/2` is given for a call of `function` given `options`.
  @doc false
  @spec discrete(keyword(), String.t()) :: keyword()
  def discrete(options, function) do
    options
    |> own(:palette, @colors, function)
    |> Keyword.put_new(:na_value, :none)
  end

  # What `Giggly.Plot.scale_color_gradientn/2` is given for a call of `function` given `options`.
  @doc false
  @spec continuous(keyword(), String.t()) :: keyword()
  def continuous(options, function), do: own(options, :colors, @gradient, function)

  # `options` with the scale's colours under `key`, which they may not give.
  defp own(options, key, colors, function) do
    if Keyword.has_key?(options, key) do
      raise ArgumentError,
            "#{function} draws in ggsketch's colours, so it takes no #{key}:, got: " <>
              inspect(options[key])
    end

    Keyword.put(options, key, colors)
  end
end

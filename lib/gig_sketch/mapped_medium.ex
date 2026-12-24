defmodule GigSketch.MappedMedium do
  @moduledoc false

  # `medium` as an aesthetic: each line drawn with the medium its rows say, on the layers ggsketch
  # 2.0.0 takes it for, those that take `medium:` (`media: true` in `GigSketch.SketchGeom`). How
  # each medium is drawn is `GigSketch.Medium`'s.
  #
  # Their rows hold a `medium` column: the mapped one, scaled, or the layer's own, the pen unless
  # given. The scale hands the media but the pen to a column's values in ggsketch's order, one each,
  # and more values than media are refused, as Giggly refuses more than it has shapes, where
  # ggsketch hands them out again with a warning. Its legend draws each key in its medium;
  # ggsketch's documentation says it has one, but it draws none unless a colour is mapped alike.
  #
  # A line whose medium is missing, or is none of them, is refused, as ggsketch refuses it.

  alias GigSketch.{Medium, Sketch}

  @doc false
  @spec scale_schema() :: keyword()
  def scale_schema do
    [
      media: [
        type: {:custom, __MODULE__, :validate_media, []},
        default: Medium.names(),
        doc:
          "The media handed to the column's values in order, a list of one or more, `:pen` among " <>
            "them if wanted. The default value is every medium but the pen, in ggsketch's order."
      ]
    ]
  end

  # `Giggly.Plot.discrete_scale/3`'s options for a scale of media, from those a call of `function`
  # gives: `media:` its palette, and the rest as they are.
  @doc false
  @spec scale(keyword(), String.t()) :: keyword()
  def scale(options, function) do
    if Keyword.has_key?(options, :palette),
      do:
        raise(
          ArgumentError,
          "#{function} takes media:, what its lines are drawn with, not palette:"
        )

    {own, others} = Keyword.split(options, [:media])
    [media: media] = NimbleOptions.validate!(own, scale_schema())

    [function: function, palette: {:manual, media}] ++ others
  end

  # The scale a mapped medium takes unless the plot gives it one.
  @doc false
  @spec default_scales() :: %{medium: keyword()}
  def default_scales, do: %{medium: [discrete: [palette: {:manual, Medium.names()}]]}

  # The sketch in the medium a line or a legend's key says, a name as text too, as a column of
  # names drawn as they are holds them.
  @doc false
  @spec drawn_in(Sketch.t(), term()) :: Sketch.t()
  def drawn_in(sketch, medium) do
    case Enum.find(drawable(), fn name -> medium in [name, Atom.to_string(name)] end) do
      nil ->
        raise ArgumentError,
              "each line's medium is one of #{Enum.map_join(drawable(), ", ", &inspect/1)}, " <>
                "but one's is #{inspect(medium)}" <> hint(medium)

      name ->
        %{sketch | medium: name}
    end
  end

  defp hint(nil) do
    ", its value missing or outside its scale's limits; give the scale na_value:, the medium " <>
      "such a line is drawn with, as GigSketch.scale_medium_discrete/2 takes it"
  end

  defp hint(_medium), do: ""

  @doc false
  @spec validate_media(term()) :: {:ok, [atom(), ...]} | {:error, String.t()}
  def validate_media([_first | _rest] = media) do
    if Enum.all?(media, fn medium -> medium in drawable() end),
      do: {:ok, media},
      else: {:error, refusal(media)}
  end

  def validate_media(media), do: {:error, refusal(media)}

  defp refusal(media) do
    "expected a list of one or more of #{Enum.map_join(drawable(), ", ", &inspect/1)}, got: " <>
      inspect(media)
  end

  defp drawable, do: [:pen | Medium.names()]
end

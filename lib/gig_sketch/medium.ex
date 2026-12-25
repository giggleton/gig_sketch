defmodule GigSketch.Medium do
  @moduledoc false

  # What a line is drawn with (`medium:`), all but the pen unpressed, which is `GigSketch.Sketch`'s
  # own strokes: each medium one ribbon or more laid over one another along the line, filled in its
  # colour, as ggsketch 2.0.0's drawings show them, measured from them over 40 seeds a medium (the
  # plan's "Group 4"):
  #
  #   * the ribbons run along the strokes `GigSketch.Rough.path/3` draws, a pass each, so they stray
  #     and bow as the pen's do and share its corners; chalk's dust is a path of its own;
  #   * a ribbon's width at a place is a multiple of the line's: from its `ends` to its `middle` and
  #     back, eased along the line's length by the smoothstep, 3s² - 2s³, s running from 0 at an
  #     end to 1 half way, then up to `jitter` of itself wider or narrower, evenly, afresh at each of
  #     the stroke's points, half to each side; a `:point` tip's is tapered to nothing by a sine too;
  #   * where the line is pressed (`GigSketch.Pressure`) that width is times the pressure at the
  #     same share of the line's length, spray's dots apart, which ggsketch presses no harder; a
  #     pressed pen is a ribbon for each of the line's passes, as wide as the line all along and no
  #     wider or narrower by chance;
  #   * its sides are mitred at a corner, a mitre at most `@longest_mitre` widths long, and none
  #     where the line doubles straight back;
  #   * a `:round` tip is half a circle, a `:square` one is cut across;
  #   * its opacity is the line's times its own. ggsketch lays both on twice, so a line at an alpha
  #     of 0.5 is drawn at 0.25; the opacities here are its as drawn, at an alpha of 1, and the
  #     line's counts once.
  #
  # A line with no length is a dot as wide as its ribbon's middle, or, where the tips are square,
  # nothing, and is pressed no harder. Spray is no ribbon but dots round its stroke
  # (`GigSketch.Spray`), each as opaque as the medium. The passes of the line, but the pen's, and
  # its dashes do nothing, as in ggsketch; its arrow, which ggsketch leaves out, is drawn by Giggly
  # on a stub `@stub` points long at each end it heads, as opaque as the ribbons together, or, in
  # spray, as the line.

  alias Giggly.Drawing.{Circle, Line, Polygon, Segment}
  alias Giggly.Geom.Mark
  alias GigSketch.{Pressure, Rough, Spray}

  @longest_mitre 3
  @stub 0.1
  # How many steps a round tip's half circle is drawn in, as ggsketch's.
  @tip_steps 7

  # Each medium's ribbons, the lowest first, those of one path together, `passes` of them alike.
  @media [
    ink: [
      %{passes: 1, ends: 0.8, middle: 1.6, jitter: 0.08, opacity: 1.0, tip: :round}
    ],
    fountain_pen: [
      %{passes: 1, ends: 0.6875, middle: 1.25, jitter: 0.12, opacity: 1.0, tip: :round}
    ],
    ballpoint: [
      %{passes: 1, ends: 0.65, middle: 0.65, jitter: 0.06, opacity: 0.81, tip: :round}
    ],
    brush: [
      %{passes: 1, ends: 0.48, middle: 3.2, jitter: 0.22, opacity: 1.0, tip: :point}
    ],
    pencil: [
      %{passes: 3, ends: 0.45, middle: 0.9, jitter: 0.25, opacity: 0.25, tip: :round}
    ],
    charcoal: [
      %{passes: 2, ends: 1.36, middle: 3.4, jitter: 0.4, opacity: 0.25, tip: :round}
    ],
    pastel: [
      %{passes: 3, ends: 1.5, middle: 3.0, jitter: 0.48, opacity: 0.16, tip: :round}
    ],
    chalk: [
      %{passes: 1, ends: 5.0, middle: 5.0, jitter: 0.9, opacity: 0.024, tip: :square},
      %{passes: 2, ends: 2.2, middle: 2.2, jitter: 0.55, opacity: 0.3025, tip: :square}
    ],
    marker: [
      %{passes: 2, ends: 2.6, middle: 2.6, jitter: 0.05, opacity: 0.25, tip: :square}
    ],
    highlighter: [
      %{passes: 1, ends: 4.2, middle: 4.2, jitter: 0.03, opacity: 0.1225, tip: :square}
    ],
    crayon: [
      %{passes: 2, ends: 1.0, middle: 2.0, jitter: 0.35, opacity: 0.36, tip: :round}
    ],
    spray: [%{passes: 1, opacity: 0.2025, tip: :dots}]
  ]

  @names Keyword.keys(@media)

  @type t ::
          :ink
          | :fountain_pen
          | :ballpoint
          | :brush
          | :pencil
          | :charcoal
          | :pastel
          | :chalk
          | :marker
          | :highlighter
          | :crayon
          | :spray

  @type hand :: %{
          required(:roughness) => number(),
          required(:bowing) => number(),
          required(:passes) => pos_integer(),
          required(:pressure) => :none | [number()],
          required(:arrow) => Giggly.Geom.arrow() | :none,
          optional(atom()) => term()
        }

  # The media, in ggsketch's order.
  @doc false
  @spec names() :: [t()]
  def names, do: @names

  # A line or segment through its `points` drawn in a medium, or by a pressed pen, as rough and as
  # bowed as `hand` says, `hand.pressure` the pressure at each point and `hand.arrow` its layer's
  # arrow.
  @doc false
  @spec draw(:pen | t(), Line.t() | Segment.t(), [Rough.point()], hand(), :rand.state()) ::
          {[Giggly.Drawing.t()], :rand.state()}
  def draw(_medium, %{color: :none}, _points, _hand, random), do: {[], random}

  def draw(medium, line, points, hand, random) do
    pressures = Pressure.shares(points, hand.pressure)

    {layers, random} =
      medium
      |> ribbons(hand)
      |> Enum.flat_map_reduce(random, fn ribbon, random ->
        settings = %{roughness: hand.roughness, bowing: hand.bowing, passes: ribbon.passes}
        {strokes, random} = Rough.path(points, settings, random)
        {Enum.map(strokes, fn stroke -> {ribbon, stroke} end), random}
      end)

    {shapes, random} =
      Enum.flat_map_reduce(layers, random, fn {ribbon, stroke}, random ->
        laid(ribbon, Enum.dedup(stroke), {line, pressures}, random)
      end)

    {shapes ++ heads(line, hand.arrow, layers), random}
  end

  defp ribbons(:pen, hand) do
    [%{passes: hand.passes, ends: 1.0, middle: 1.0, jitter: 0.0, opacity: 1.0, tip: :round}]
  end

  defp ribbons(medium, _hand), do: Keyword.fetch!(@media, medium)

  # One ribbon along a stroke, pressed as its line is, or its dots; a stroke with no length is a
  # dot, or nothing.
  defp laid(%{tip: :dots} = spray, stroke, {line, _pressures}, random),
    do: Spray.draw(stroke, line, spray.opacity * line.opacity, random)

  defp laid(%{tip: :square}, [_only], _line, random), do: {[], random}

  defp laid(ribbon, [{x, y}], {line, _pressures}, random) do
    dot = %Circle{
      x: x,
      y: y,
      radius: ribbon.middle * line.stroke_width / 2,
      fill: line.color,
      fill_opacity: ribbon.opacity * line.opacity,
      color: :none
    }

    {[dot], random}
  end

  defp laid(ribbon, stroke, {line, pressures}, random) do
    lengths = stroke |> tl() |> Enum.zip_with(stroke, fn to, from -> distance(from, to) end)
    directions = Enum.zip_with([stroke, tl(stroke), lengths], &direction/1)
    {halves, random} = halves(lengths, ribbon, {line.stroke_width, pressures}, random)

    sides =
      Enum.zip_with([stroke, across(directions), halves], fn [{x, y}, {right, up}, half] ->
        {{x + right * half, y + up * half}, {x - right * half, y - up * half}}
      end)

    {left, right} = Enum.unzip(sides)
    finish = tip(ribbon.tip, List.last(stroke), List.last(directions), List.last(halves))
    start = tip(ribbon.tip, hd(stroke), reversed(hd(directions)), hd(halves))

    polygon = %Polygon{
      points: left ++ finish ++ Enum.reverse(right) ++ start,
      fill: line.color,
      fill_opacity: ribbon.opacity * line.opacity,
      color: :none
    }

    {[polygon], random}
  end

  # Half the ribbon's width at each of its stroke's points.
  defp halves(lengths, ribbon, {stroke_width, pressures}, random) do
    total = Enum.sum(lengths)
    shares = Enum.map([0.0 | Enum.scan(lengths, &Kernel.+/2)], fn along -> along / total end)

    shares
    |> Enum.zip(Pressure.at(pressures, shares))
    |> Enum.map_reduce(random, fn {share, pressure}, random ->
      {unit, random} = :rand.uniform_s(random)
      width = width(ribbon, share) * (1 + ribbon.jitter * (2 * unit - 1))
      {width * pressure * stroke_width / 2, random}
    end)
  end

  # A ribbon's width before its jitter, a share of the way along, in widths of the line.
  defp width(%{tip: :point} = ribbon, share),
    do: swell(ribbon, share) * :math.sin(:math.pi() * share)

  defp width(ribbon, share), do: swell(ribbon, share)

  defp swell(%{ends: ends, middle: middle}, share) do
    inward = 2 * min(share, 1 - share)
    ends + (middle - ends) * inward ** 2 * (3 - 2 * inward)
  end

  # The way across the line at each of its points, left of it, as long as a side there reaches for
  # each point of half the ribbon's width: 1 along a straight run, a mitre at a corner.
  defp across([first | _rest] = directions) do
    [first | directions]
    |> Enum.chunk_every(2, 1, [List.last(directions)])
    |> Enum.map(fn [{before_x, before_y} = before, {beyond_x, beyond_y}] ->
      {sum_x, sum_y} = {before_x + beyond_x, before_y + beyond_y}
      sum = :math.sqrt(sum_x ** 2 + sum_y ** 2)

      if sum < 1.0e-6,
        do: left(before),
        else: scaled(left({sum_x / sum, sum_y / sum}), min(2 / sum, @longest_mitre))
    end)
  end

  # The points round a tip from the ribbon's left to its right, facing `direction`, its two sides'
  # ends left out.
  defp tip(:round, {x, y}, {along_x, along_y} = direction, half) do
    {left_x, left_y} = left(direction)

    Enum.map(1..(@tip_steps - 1), fn step ->
      angle = :math.pi() * step / @tip_steps
      {side, ahead} = {half * :math.cos(angle), half * :math.sin(angle)}
      {x + left_x * side + along_x * ahead, y + left_y * side + along_y * ahead}
    end)
  end

  defp tip(_square_or_point, _place, _direction, _half), do: []

  # The line's arrowheads, each on a stub at its end of the last ribbon. Which ends have one is
  # told by the line's own head, which is Giggly's to read, being one that `arrow`, the layer's,
  # makes: a line drawn in pieces, its look changing along it, has heads of its layer's at its own
  # ends alone.
  defp heads(%{arrow: :none}, _arrow, _layers), do: []

  defp heads(line, arrow, layers) do
    {_ribbon, stroke} = List.last(layers)
    opacity = head_opacity(layers) * line.opacity
    places = Enum.dedup(stroke)

    # A line of no length has one place, so no end to head.
    for {ends, [tip, behind | _rest]} <- [first: places, last: Enum.reverse(places)],
        headed?(line, arrow, ends),
        do: head(line, %{arrow | ends: ends}, tip, behind, opacity)
  end

  # A head as faint as one of spray's dots would be lost among them.
  defp head_opacity([{%{tip: :dots}, _stroke}]), do: 1.0

  defp head_opacity(layers),
    do: 1 - Enum.reduce(layers, 1.0, fn {ribbon, _}, clear -> clear * (1 - ribbon.opacity) end)

  defp headed?(line, arrow, ends) do
    heads =
      for ends <- [ends, :both],
          alpha <- [line.opacity, nil],
          do: Mark.head(%{arrow | ends: ends}, line.color, alpha)

    line.arrow in heads
  end

  defp head(line, arrow, {x, y} = tip, behind, opacity) do
    {back_x, back_y} = direction([tip, behind, distance(tip, behind)])
    back = {x + back_x * @stub, y + back_y * @stub}

    %Line{
      points: if(arrow.ends == :first, do: [tip, back], else: [back, tip]),
      color: line.color,
      opacity: opacity,
      stroke_width: line.stroke_width,
      line_end: line.line_end,
      line_join: line.line_join,
      mitre_limit: line.mitre_limit,
      arrow: Mark.head(arrow, line.color, opacity)
    }
  end

  defp direction([{from_x, from_y}, {to_x, to_y}, length]),
    do: {(to_x - from_x) / length, (to_y - from_y) / length}

  defp left({x, y}), do: {-y, x}
  defp reversed({x, y}), do: {-x, -y}
  defp scaled({x, y}, by), do: {x * by, y * by}

  defp distance({from_x, from_y}, {to_x, to_y}),
    do: :math.sqrt((to_x - from_x) ** 2 + (to_y - from_y) ** 2)
end

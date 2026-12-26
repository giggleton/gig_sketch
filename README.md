# GigSketch

Hand-drawn layers and themes for [Giggly](https://github.com/giggleton/giggly), after R's
ggsketch: a sketched layer for each of Giggly's common geoms, from bars and areas to box plots,
contours and reference lines, and a theme whose frame may be drawn by hand.

## Installation

Add it to your dependencies in `mix.exs`, beside Giggly, and gig_repel for the sketched labels that
keep apart, `geom_sketch_text_repel/3` and `geom_sketch_label_repel/3`; without gig_repel,
GigSketch has every function but those two:

```elixir
def deps do
  [
    {:giggly, "~> 0.5.0"},
    {:gig_sketch, "~> 0.1.0"},
    {:gig_repel, "~> 0.1.0"}
  ]
end
```

In a Livebook notebook's setup cell, install `kino_giggly` with them, which draws the plot a cell
ends with:

```elixir
Mix.install([
  {:giggly, "~> 0.5.0"},
  {:gig_sketch, "~> 0.1.0"},
  {:gig_repel, "~> 0.1.0"},
  {:kino_giggly, "~> 0.4.0"}
])
```

## Use

Each `geom_sketch_*` function adds a layer to a `Giggly.Plot`, drawn as Giggly's own geom of that
kind draws it and then by hand, and `theme_sketch/2` puts the plot on cream paper:

```elixir
%{"x" => ["a", "b", "c", "a", "b", "c"], "y" => [3, 5, 2, 1, 2, 4], "g" => ~w(p p p q q q)}
|> Giggly.Plot.new(%{x: :x, y: :y, fill: :g})
|> GigSketch.geom_sketch_col(roughness: 1.5, fill_style: :cross_hatch)
|> GigSketch.theme_sketch(rough_frame: true)
|> Giggly.to_svg()
```

The layers, each named for the Giggly function whose marks it draws:

- bars and tiles: `geom_sketch_col/3`, `geom_sketch_bar/3`, `geom_sketch_histogram/3`,
  `geom_sketch_rect/3`, `geom_sketch_tile/3`, `geom_sketch_bin_2d/3` and `geom_sketch_hex/3`;
- areas: `geom_sketch_area/3`, `geom_sketch_ribbon/3`, `geom_sketch_density/3`,
  `geom_sketch_polygon/3`, `geom_sketch_violin/3`, `geom_sketch_contour_filled/3` and
  `geom_sketch_density_2d_filled/3`;
- a map's features: `geom_sketch_sf/3`, a polygon's holes left clear;
- lines: `geom_sketch_line/3`, `geom_sketch_path/3`, `geom_sketch_step/3`,
  `geom_sketch_freqpoly/3`, `geom_sketch_function/3`, `geom_sketch_segment/3`,
  `geom_sketch_curve/3`, `geom_sketch_spoke/3`, `geom_sketch_rug/3`, `geom_sketch_quantile/3`, `geom_sketch_contour/3`,
  `geom_sketch_density_2d/3` and `geom_sketch_qq_line/3`;
- reference lines: `geom_sketch_abline/3`, `geom_sketch_hline/3` and `geom_sketch_vline/3`;
- points and dots, as loops: `geom_sketch_point/3`, `geom_sketch_jitter/3`,
  `geom_sketch_count/3`, `geom_sketch_qq/3` and `geom_sketch_dotplot/3`;
- circles and ellipses: `geom_sketch_circle/3` and `geom_sketch_ellipse/3`, each radius in its
  axis's units;
- arrows: `geom_sketch_arrow/3`, each bent, headed at either end or both and labelled at its
  tail, drawn in no legend unless `show_legend:` says so;
- callouts: `geom_sketch_callout/3`, each label in a rounded box with a leader, straight,
  elbowed or curved, to its target, drawn in no legend unless `show_legend:` says so;
- brackets: `geom_sketch_bracket/3`, each across its `xmin` to its `xmax` at its `y`, tipped
  down the page at both ends and labelled over its middle, drawn in no legend unless
  `show_legend:` says so;
- marks round groups: `geom_sketch_mark_circle/3`, `geom_sketch_mark_ellipse/3`,
  `geom_sketch_mark_rect/3` and `geom_sketch_mark_hull/3`, one round each group's points, a little
  larger than they need (`expand:`);
- repelled labels, where the project lists gig_repel: `geom_sketch_text_repel/3` and
  `geom_sketch_label_repel/3`, each label moved off the others and off the points and joined to
  its own by a leader, the leaders and the labels' boxes drawn by hand and the text not, drawn in
  no legend unless `show_legend:` says so;
- summaries: `geom_sketch_boxplot/3`, `geom_sketch_crossbar/3`, `geom_sketch_errorbar/3`,
  `geom_sketch_linerange/3`, `geom_sketch_pointrange/3` and `geom_sketch_smooth/3`;
- annotations: `annotate_sketch/3`, points, lines, paths, segments, rectangles, polygons,
  circles, ellipses, arrows, callouts and brackets placed by values given in the call, each look
  one value or one per annotation, `annotate_sketch_underline/2` and `annotate_sketch_highlight/2`.

Bars, histograms, rectangles, tiles, points, segments, spokes, circles and ellipses may map
`roughness` from the data, each mark drawn as rough as its value, from 0.01 to 0.75 unless
`scale_roughness_continuous/2` says otherwise; it draws no legend unless its `guide:` asks for one.
The layers that take `medium:` may map `medium`, each group's line drawn with a medium of its own,
as `scale_medium_discrete/2` hands them out, and each legend key too. Lines, paths, frequency
polygons, functions, contours, 2D densities and quantile-quantile lines may map `pressure`, how
hard they are pressed: a line's width along its length is its own times each row's value, from 0.2
to 1.6 unless `scale_pressure_continuous/2` says otherwise, with no legend unless asked for one.

Each takes Giggly's options for its marks and its stat, and the hand's: `roughness:`, `bowing:`,
`n_passes:` and `seed:`, the same seed drawing the same plot. Lines, paths, steps, segments, spokes, frequency
polygons, functions, contours, 2D densities and quantile lines take `medium:`, what they are drawn
with: `:pen`, `:ink`, `:fountain_pen`, `:ballpoint`, `:brush`, `:pencil`, `:charcoal`, `:pastel`,
`:chalk`, `:marker`, `:highlighter`, `:crayon` or `:spray`. The filled ones take the fill's too:
`fill_style:` (`:hachure`, `:cross_hatch`, `:dashed`, `:dots`, `:zigzag`, `:zigzag_line`,
`:stipple`, `:pencil_shade`, `:scribble`, `:watercolor` or `:solid`), `hachure_angle:`, `hachure_gap:` and
`fill_weight:`. Bars, histograms, rectangles and tiles take `corner_radius:`, from 0 to 1, each
corner a quarter of an ellipse that share of half the mark's width across and of half its height
up.

`theme_sketch/2`'s `rough_frame: true` draws the frame by hand too: the major grid lines, the panel's
border, the ticks, the facets' strips and a colour bar's frame and ticks. `element_sketch_line/1`
and `element_sketch_rect/1` draw one line or rectangle of any theme by hand:

```elixir
line = GigSketch.element_sketch_line(roughness: 1)
Giggly.Plot.theme(plot, panel_grid_major: line, panel_grid_minor: line, axis_ticks: line)
```

Its `dark: true` draws the plot on a dark ground, and its `paper:` on `:notebook`, `:graph`,
`:dotted`, `:aged`, `:blueprint`, `:chalkboard` or `:kraft` paper. `element_sketch_paper/2` puts one
of those papers behind the panels of any theme:

```elixir
GigSketch.theme_sketch(plot, paper: :chalkboard, rough_frame: true)
Giggly.Plot.theme(plot, panel_background: GigSketch.element_sketch_paper(:graph))
```

A mark given no colour is drawn in the theme's ink: black, or pale on a dark ground.

`sketch_style/3` sets a paper, an ink and the colours of the plot's groups together, as `:notebook`,
`:chalkboard`, `:blueprint`, `:field_notes` or `:graphite`. `scale_color_sketch/2` and
`scale_fill_sketch/2` give groups ggsketch's eight colours under any theme, `sketch_palette/1`
returns them, or a blend of more, and `scale_color_sketch_c/2` and `scale_fill_sketch_c/2` give
numbers its gradient:

```elixir
GigSketch.sketch_style(plot, :chalkboard, rough_frame: true)
GigSketch.scale_fill_sketch(plot, name: "Class")
```

The repelled labels are laid out by gig_repel, an optional dependency, so
`geom_sketch_text_repel/3` and `geom_sketch_label_repel/3` are defined only where a project lists
it beside gig_sketch; one added later wants `mix deps.compile gig_sketch --force`.

The [changelog](CHANGELOG.md) says what each release changed, and the notebook
[`notebooks/gig_sketch.livemd`](https://github.com/giggleton/gig_sketch/blob/main/notebooks/gig_sketch.livemd)
draws the layers and their options at work.

## Relationship to ggsketch

Checked against ggsketch 2.0.0 on ggplot2 4.0.3 and R 4.6.1: its defaults, its options and what
it draws. Its code is not ported; the sketching is built from the methods it cites, and its
wobble, being random, is matched by how far its strokes stray, not stroke for stroke.

Where it differs:

- `hachure_gap:` is in millimetres, as every length a Giggly layer takes is, or `:auto`.
- A hatched fill's lines end on the outline; ggsketch's can stop short of it or run past it. A
  pencil shade's strokes stay inside the outline, bowing inward along it; ggsketch's turned
  and bowed strokes can run past it. A scribble's lines end inside the outline, drawn back from it
  at random; ggsketch's run past it by about half the gap, its turns outside the mark.
- A zigzag or a scribble is joined only inside the mark, its stroke broken where a join would
  leave it; ggsketch's joins cross a notch or a hole.
- A watercolour's washes are cut to the outline, and its specks lie wholly inside it; ggsketch's
  outer washes spill past it and into a notch. Its washes and specks are as opaque as their share
  of the fill's alpha; ggsketch's take no alpha.
- Every shape's fill is spaced by the rule ggsketch uses for rectangles, 15% of its smaller side
  between 0.04 and 0.4 inches, so a wide area's lines lie further apart, and its stipple's dots
  are fewer and bigger, than ggsketch's. ggsketch spaces a circle's or an ellipse's by 7% of its
  smaller diameter, unbounded.
- A circle or an ellipse takes no `bowing:`; ggsketch's takes it and draws its loops unbowed.
- `corner_radius:` outside 0 to 1 is refused; ggsketch takes it as the nearer end.
- An annotation titles no axis; ggsketch's, built from its layer functions, titles an axis the
  plot's mapping leaves untitled. `annotate_sketch_underline/2` refuses `strokes: 0`, where
  ggsketch draws one stroke, and `annotate_sketch_highlight/2` needs only one of `xend:` and
  `yend:`, where ggsketch needs both.
- An arrow's `arrow_length:` is in millimetres, or `:auto`; ggsketch's is in inches. Its head is
  named by `arrow_head:` alone, ggsketch's `arrow_type` left out, its `"closed"` the
  `:triangle_filled` head. An annotated arrow is `annotate_sketch(plot, :arrow, ...)`; there is no
  `annotate_sketch_arrow`.
- A callout's `padding:` and `arrow_length:` are in millimetres; ggsketch's are in inches. An
  annotated callout is `annotate_sketch(plot, :callout, ...)`; there is no
  `annotate_sketch_callout`.
- A bracket's `tip_length:` is a share of the panel's height, as ggsketch's is. An annotated
  bracket is `annotate_sketch(plot, :bracket, ...)`, where ggsketch's `annotate_sketch()` takes no
  bracket. A bracket missing its line type draws its label alone; ggsketch stops with an error.
- Repelled labels are laid out by gig_repel, after ggrepel, where ggsketch has a simpler layout of
  its own that can leave a label over a point, or a leader behind another label. They keep
  ggsketch's room round them by default, but settle in places of their own. A leader starts just
  past its point, and stops 1.8 points short of bare text; ggsketch's starts on the point and
  stops 5 points short.
- Repelled labels take gig_repel's options, lengths in its lines of 14.4 points, where ggsketch's
  are in inches: `min_segment_length:` for ggsketch's `min_segment`, `label_padding:` for its
  `padding`. A leader is as wide as `segment_linewidth:` says; ggsketch's as `linewidth`, its
  box's outline's width.
- A line in a `medium:` but the pen counts `alpha:` once, so 0.5 draws it half as opaque;
  ggsketch counts it twice, so 0.5 draws it a quarter as opaque. At an alpha of 1 the two are alike.
  Its `arrow:` is drawn, where ggsketch leaves it out. A line whose colour or width changes along
  it is drawn in pieces, each a stroke of its own; ggsketch draws one, in the first row's.
- A mapped `roughness` is drawn by histograms, 2D bins and quantile points too; ggsketch's take
  the mapping and draw at their own roughness. A legend asked for shows each key as rough as its
  value; ggsketch's keys are all alike. A mark whose roughness is missing is refused with what to
  do about it, `na_value:`, where ggsketch stops with an error of R's; so is one below 0, which
  ggsketch draws. Its second name for the scale, `scale_roughness()`, is left out.
- A mapped `medium` draws a legend, each key in its medium. ggsketch's documentation gives it one,
  but it draws none unless a colour is mapped alike, and then its keys are all alike. More values
  than media are refused; ggsketch hands the media out again, with a warning. `media:` is a list in
  order; to name each value's medium, as R's named `media` does, use
  `Giggly.Plot.scale_discrete_manual/3`.
- `pressure` is mapped, never given as an option: one pressure for a whole layer is its
  `linewidth:`. ggsketch takes `pressure = 2` too. A line with one row's pressure alone is pressed
  so all along, where ggsketch stops with an error; one whose colour or width changes along it is
  drawn in pieces, as above, the pressure running on through them; and one broken where a row has
  no place stays broken, where ggsketch joins across it. A pressure below 0 is refused, which
  ggsketch draws as 0. A legend asked for by the scale is drawn, each key pressed as its value;
  ggsketch's needs `show.legend = TRUE` too, and its keys are all alike. Its second name for the scale, `scale_pressure()`, is left out.
- There is no `coord_sketch()` or `coord_sketch_polar()`, which draw the grid lines, and the first
  the ticks, by hand under any theme: the three theme settings above do, on `coord_radial/2` too.
  A complete theme chosen after them drops them, where ggsketch's coordinates keep their grid.
- `element_sketch_line/1` and `element_sketch_rect/1` refuse a roughness or a bowing below 0 and
  fewer passes than 1, which ggsketch draws.
- Marks given no colour follow the theme's ink, their greys mixed from it and the theme's paper,
  and a dark ground makes them pale; ggsketch's stay black on its dark ground and dark papers.
- A `paper:` takes `rough_frame: true`; ggsketch stops with an error. `dark: true` changes nothing on
  a pale paper, where ggsketch writes pale text on it. The strips of a dark frame drawn by hand
  have pale text, where ggsketch's is near black. `coord_radial/2`'s panel is papered inside its
  outline, where ggsketch leaves it white.
- `element_sketch_paper/2` takes its ground as `fill:`; ggsketch's `ground` is left out. An aged
  paper's blotches are as many, as large and as faint as ggsketch's, but in places of their own.
- A watercolour's edges are as rough on one paper as on another; ggsketch's `theme_sketch()` roughens
  them to suit its paper.
- `sketch_style/3`'s marks given no colour are in the style's ink; ggsketch's stay black. Its colours
  are the theme's, so a column of numbers keeps its gradient, where ggsketch stops with an error
  unless `palette = FALSE`, and a colour scale given before it is kept. A missing value is grey;
  ggsketch leaves it undrawn, as `scale_color_sketch/2` and `scale_fill_sketch/2` do here too.
- More groups than a scale or a style has colours are refused, as Giggly refuses them for any list;
  ggsketch blends as many as it needs. `sketch_palette/1` gives the blend, to within 1 in 255 of
  ggsketch's, for `Giggly.Plot.scale_color_manual/2`; it has no `interpolate:` to repeat the eight.
- Not yet: ggsketch's layers of its own (pies, radar charts and the rest).

## License

MIT; see [LICENSE](LICENSE). The colours, papers and other values taken from ggsketch, by Arijit
Ghosh, are listed with its license in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

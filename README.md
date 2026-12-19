# GigSketch

Hand-drawn layers and themes for [Giggly](https://github.com/giggleton/giggly), after R's
ggsketch: sketched columns, bars, rectangles, polygons, lines, paths and points, and a theme whose
frame may be drawn by hand.

Not yet released: it rests on a drawing surface Giggly has not released.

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

The layers are `geom_sketch_col/3`, `geom_sketch_bar/3`, `geom_sketch_rect/3`,
`geom_sketch_polygon/3`, `geom_sketch_line/3`, `geom_sketch_path/3` and `geom_sketch_point/3`.
Each takes Giggly's options for its marks, and the hand's: `roughness:`, `bowing:`, `n_passes:`
and `seed:`, the same seed drawing the same plot. The filled ones take the fill's too:
`fill_style:` (`:hachure`, `:cross_hatch` or `:solid`), `hachure_angle:`, `hachure_gap:` and
`fill_weight:`.

## Relationship to ggsketch

Checked against ggsketch 2.0.0 on ggplot2 4.0.3 and R 4.6.1: its defaults, its options and what
it draws. Its code is not ported; the sketching is built from the methods it cites, and its
wobble, being random, is matched by how far its strokes stray, not stroke for stroke.

Where it differs:

- `hachure_gap:` is in millimetres, as every length a Giggly layer takes is, or `:auto`.
- A hatched fill's lines end on the outline; ggsketch's can stop short of it or run past it.
- A polygon's hatching is spaced by the rule ggsketch uses for rectangles.
- Not yet: `roughness` mapped from the data, `corner_radius:`, a line's `medium:`, and
  `theme_sketch()`'s `dark` and `paper`.

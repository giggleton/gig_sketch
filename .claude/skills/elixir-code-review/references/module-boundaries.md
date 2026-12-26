# Module boundaries

**Applies to:** `lib/**/*.ex`.

## The rule

gig_sketch is one small library with one API module, `GigSketch`: its layer functions and its
theme are what a user calls. The geom modules beneath it are what those functions hand Giggly,
each drawing through one of Giggly's own geoms and wrapping what it draws in the sketch style; the
geometry, the randomness and the style are internal (`@moduledoc false`). Toward Giggly,
gig_sketch is a plugin, and uses only Giggly's plugin API: the behaviours it adopts
(`Giggly.Geom`) and the modules and functions Giggly documents for plugins, its drawing surface
(`Giggly.Drawing`) among them. A call into a `@doc false` part of Giggly is a finding. **One is open,
known and not yet decided**: `Giggly.Geom` lists the geoms a plugin may draw through ("Drawing by
delegation"), and gig_sketch draws through others too, such as `Giggly.Geom.Boxplot`, which Giggly
leaves undocumented. A new one is reported as adding to it.

Nothing checks this but the review. gig_sketch has no `use Boundary`, and Giggly's boundary
exports everything, so a call into a Giggly module or function that is `@moduledoc false` or
`@doc false` compiles cleanly and breaks on a Giggly release that changes it.

## Findings

### 1. Reaching into Giggly's internals — High

A call into a Giggly module or function that Giggly does not document — `@moduledoc false`, `@doc
false`, or a struct's fields read where Giggly offers no accessor — or a dependence on how Giggly
behaves inside a stage that its documentation does not promise.

```elixir
# in GigSketch.Ridgeline — finding
Giggly.Assembly.Internal.place(frame)
```

Before filing, open the Giggly module in `deps/giggly`, the version `mix.lock` names, and check what
it documents. If what gig_sketch needs has no documented way in, the finding says so, and the fix is
a request to Giggly's plugin API — Giggly is worked on in its own session, never patched from here
— not the call.

### 2. Logic in the wrong module — Medium

A rule that belongs to one module computed in another: a density detail worked out in the geom, a
drawing detail in the stat, or the API module's layer function doing more than naming the stat
and geom and passing options through to `Giggly.Plot.layer/3`. The consequence to point at is
the one in this library: testable only through a whole plot, or computed twice.

### 3. Circular dependencies between modules — Medium

Two gig_sketch modules each calling the other. Report once with both directions named. The fix is
usually passing data in rather than calling back.

### 4. A pure function that is no longer pure — High

Every gig_sketch function is pure: a stat or geom callback computes from its arguments, as Giggly's
plugin behaviours require, and the mutation runner rests on it (`warm.exs`'s opening comment). A
clock read, a config read (`Application.get_env`), unseeded randomness, a process, ETS or
persistent term, or IO is a finding; so is an Nx call that reads the process's default backend
instead of naming one. The fix is the same every time: take the value as an argument or an option.

## Not a finding

- **Calling Giggly's documented API.** `Giggly.Plot.layer/3`, `Giggly.DataFrame` functions, the
  callbacks of `Giggly.Stat` and `Giggly.Geom`, delegating a draw to a documented geom: this is
  the design. The most likely false positive in the file.
- **Passing Giggly's structs around.** Receiving a frame and reading it through `Giggly.DataFrame`
  is a value being used, not a boundary being crossed.
- **The stat and geom modules being public.** Each is named in its layer's `stat:`/`geom:`, so a
  user may reach them; their moduledocs say what they are.
- **Test files.** Tests legitimately reach through `Giggly.layer_data/1` and the like. Don't review
  `test/` under this rule.
- **A documented exception.** A comment explaining why an internal is used, approved by Steve, is
  a decision already made; note it in one line at most.

## Judgment calls

The question that resolves most cases: **would this still compile and pass its tests if Giggly
changed how something it does not document is implemented?** The answer should be yes.

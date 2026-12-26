# gig_sketch

Hand-drawn layers and themes for Giggly, as a Giggly plugin after R's ggsketch: sketched geoms,
each drawing through one of Giggly's own geoms, or a geom of its own where Giggly has none (circles
and ellipses), and handing what it draws to a sketch style, and
`theme_sketch()`, whose frame may be drawn in that style, all on `GigSketch`. It takes Giggly
from Hex (`mix.exs`), whose drawing surface it proves; Giggly is worked on in its own
session, never edited from here. The scope and its decisions are in the Giggly plan
`~/.claude/plans/giggly-sized-drawings.md`, "Step 3, gig_sketch".

Its repelled labels draw through gig_repel's geoms, an optional dependency. Their modules and
functions are defined only where it is loaded, and `mix quality` compiles once without it
(`GIG_SKETCH_WITHOUT_REPEL=1`, in `_build/without_repel`).

## Working here

- The commit gate and its hooks are wired by this repository's own `.claude/settings.json`, so
  they fire only for a session whose working directory is this repository; a commit made from
  another repository's session is judged by that repository's gate, not this one.
- **Run `mix quality` bare before every commit** — never piped or filtered, so its failure is
  seen. It stops at the first failing step: format check, `hex.audit`, compile and test with
  warnings as errors, `credo --strict`.
- **The passes, and when:**
  - before a commit touching `test/`: the `elixir-code-review` skill, then `docs-sync`;
  - after every commit that changes `lib/` code: the `mutation-testing` skill, over that commit,
    before anything else is committed.

  Each skill's last step records its mark under `.git/claude-skill-marks/`, in a call of its own;
  `.claude/hooks/commit-gate.sh` denies the commit until the marks are current. A mark is made only
  by finishing its skill, never to get past the gate.
- **Commit, push and tag only on Steve's word**, a release in [RELEASE.md](RELEASE.md)'s order.
  Publishing to Hex needs Steve's keys, and is never done by an agent.

## ggsketch

ggsketch is MIT, but its code is never ported here: the sketching is built from the methods it
cites, Wood et al. 2012 (§4) and Shihn's 2020 rough.js post, and from its drawings as measured (the
hand's line is fitted to them). Its numbers and drawings are observed
by running it, the Docker image `giggly-r:ggplot2-4.0.3-ggsketch`, and its wobble, being random,
is matched only by behaviour and within the band measured from its drawings, never point for
point. What is taken from it is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

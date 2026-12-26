# Releasing GigSketch

A release goes in one order, and nothing but this file enforces it. The documentation links each
function to its source at the tag `v<version>` (`source_ref` in `mix.exs`), so the tag is pushed
before the package is published.

Publishing to Hex needs the maintainer's Hex keys; it is never done by an agent.

1. **Take Giggly and gig_repel from Hex**, wherever `mix.exs` takes either by path. Once the release
   this one needs is on Hex, switch its entry in `mix.exs` from the path to its version, then
   re-run `mix deps.get` and commit the change with `mix.lock`. gig_repel is released before this
   package, and for the same minor version of Giggly.

2. **Set the version.** In `mix.exs`, set `@version` to the release, say `"0.1.0"`. The
   installation lines in `README.md` and the notebook's setup cell move with it, and with the
   versions of Giggly, gig_repel and kino_giggly it is released for; until it is published the
   notebook does not install.

   In the same commit, finish the release's entry in `CHANGELOG.md`: read the commits since the
   last tag, name what a user gains and, under "Breaking changes", what stops working, and put the
   release's date where it says unreleased. Hex dates a release in UTC.

3. **See the gate pass**: `mix quality` locally, and CI on that commit.

4. **Check the package.**

   ```bash
   mix hex.build --unpack
   ```

   The unpacked package should hold `lib/`, `mix.exs`, `.formatter.exs`, `README.md`,
   `CHANGELOG.md`, `LICENSE` and `THIRD_PARTY_NOTICES.md`, beside Hex's own `hex_metadata.config`,
   and nothing else. Its dependencies should list gig_repel as optional: `GIG_SKETCH_WITHOUT_REPEL`
   set in the shell leaves it out. Delete the unpacked directory afterwards.

5. **Tag and push.**

   ```bash
   git tag v0.1.0
   git push origin main v0.1.0
   ```

6. **Publish.**

   ```bash
   mix hex.publish
   ```

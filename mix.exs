defmodule GigSketch.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/giggleton/gig_sketch"

  def project do
    [
      app: :gig_sketch,
      version: @version,
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      aliases: aliases(),
      description:
        "Hand-drawn layers and themes for Giggly: sketched geoms and a sketched frame.",
      source_url: @source_url,
      package: [
        licenses: ["MIT"],
        links: %{"GitHub" => @source_url},
        files: [
          "lib",
          "mix.exs",
          ".formatter.exs",
          "README.md",
          "CHANGELOG.md",
          "LICENSE",
          "THIRD_PARTY_NOTICES.md"
        ]
      ],
      docs: [main: "GigSketch", source_ref: "v#{@version}", extras: ["CHANGELOG.md"]]
    ]
  end

  # `mix quality` runs in test, the environment its `mix test` step needs.
  def cli do
    [preferred_envs: [quality: :test]]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  # Giggly holds the plugin API this package builds on: its drawing surface (`Giggly.Drawing`, its
  # shapes and styles), first released in 0.5.0. NimbleOptions checks the options the package takes
  # itself, and Scales blends its colours.
  defp deps do
    [
      {:giggly, "~> 0.5.0"},
      {:nimble_options, "~> 1.1"},
      {:scales, "~> 0.2"},
      {:gig_datasets, "~> 0.2.0", only: [:dev, :test]},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      # Pinned exactly: the mutation-testing skill's runner builds mutants through muex's library
      # internals, checked against this version, so an upgrade re-checks the runner.
      {:muex, "== 0.11.3", only: [:dev, :test], runtime: false}
    ] ++ gig_repel()
  end

  # gig_repel lays out the repelled labels, when the user's project lists it; without it, GigSketch
  # defines no `geom_sketch_text_repel/3` or `geom_sketch_label_repel/3`.
  # `GIG_SKETCH_WITHOUT_REPEL=1` leaves it out, as a project that does not list it builds GigSketch,
  # for the gate step that checks that build.
  defp gig_repel do
    if System.get_env("GIG_SKETCH_WITHOUT_REPEL") in ["1", "true"] do
      []
    else
      [{:gig_repel, "~> 0.1.0", optional: true}]
    end
  end

  # The commit gate: run bare before every commit; it stops at the first step that fails.
  defp aliases do
    [
      quality: [
        "format --check-formatted",
        "hex.audit",
        "compile --warnings-as-errors",
        "test --warnings-as-errors",
        "cmd env GIG_SKETCH_WITHOUT_REPEL=1 MIX_BUILD_ROOT=_build/without_repel MIX_ENV=test " <>
          "mix compile --warnings-as-errors",
        "credo --strict"
      ]
    ]
  end
end

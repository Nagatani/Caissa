defmodule Caissa.MixProject do
  use Mix.Project

  @version "0.4.0"
  @source_url "https://github.com/Nagatani/Caissa"

  def project do
    [
      app: :caissa,
      version: @version,
      elixir: "~> 1.17",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      aliases: aliases(),
      deps: deps(),
      description: "Online multiplayer board games for Phoenix: write the rules and a board",
      package: package(),
      docs: docs(),
      source_url: @source_url
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      mod: {Caissa.Application, []},
      # ExUnit is only used by Caissa.GameConformance, in the tests of games
      extra_applications: [:logger, ex_unit: :optional]
    ]
  end

  def cli do
    [preferred_envs: [precommit: :test]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:phoenix, "~> 1.8.18"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_view, "~> 1.2.0"},
      {:phoenix_pubsub, "~> 2.1"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:bandit, "~> 1.5", only: :test},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:ex_doc, "~> 0.38", only: :dev, runtime: false}
    ]
  end

  # The app in server/ has its own setup and precommit
  defp aliases do
    [
      setup: ["deps.get", "cmd --cd server mix setup"],
      precommit: [
        "compile --warnings-as-errors",
        "deps.unlock --unused",
        "format",
        "test",
        "cmd --cd server mix precommit"
      ]
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(lib priv assets/js package.json mix.exs .formatter.exs README.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: [
        "README.md": [title: "Caissa"],
        "docs/tutorial.md": [],
        "docs/installation.md": [],
        "docs/adding_a_game.md": [],
        "docs/external_frontend.md": [],
        "docs/deploy_flyio.md": [],
        "docs/architecture.md": []
      ]
    ]
  end
end

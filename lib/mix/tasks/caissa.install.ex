defmodule Mix.Tasks.Caissa.Install do
  @shortdoc "Adds Caissa to a Phoenix app"

  @moduledoc """
  Adds Caissa to an app made with `mix phx.new`.

      $ mix caissa.install
      $ mix caissa.install --path /play

  It edits the router, the assets, the formatter and `config/config.exs`. Running it again
  changes nothing. When a file does not look as expected, it is left alone and the change to
  make by hand is printed.

  ## Options

    * `--path` - where the lobby is served (default: `/games`)
  """

  use Mix.Task

  alias Mix.Tasks.Caissa.Gen.Game

  @impl true
  def run(args) do
    {opts, []} = OptionParser.parse!(args, strict: [path: :string])
    path = Keyword.get(opts, :path, "/games")

    unless path =~ ~r{\A(/|(/[a-z0-9_-]+)+)\z} do
      Mix.raise("Invalid --path #{inspect(path)}. Use a path like /games")
    end

    app = to_string(Mix.Project.config()[:app])

    unless app != "caissa" and File.exists?("mix.exs") do
      Mix.raise("Run mix caissa.install in the folder of your Phoenix app")
    end

    # The asset bundlers only look in deps/
    unless Mix.Project.deps_paths()[:caissa] == Path.expand("deps/caissa") do
      Mix.raise("""
      Caissa must be in deps/, so add it from Git or Hex instead of with :path. In an
      umbrella project, follow the manual steps in docs/installation.md
      """)
    end

    install(app, path)

    Mix.shell().info("""

    Caissa is installed. Start the server and open http://localhost:4000#{path}

        mix phx.server

    To make your own game:

        mix caissa.gen.game my_game
    """)
  end

  @doc false
  def install(app, path) do
    web = "lib/#{app}_web"

    edit("config/config.exs", "config :caissa, :games", &config/1, """
    #{games_config()}
    """)

    edit("#{web}/router.ex", "caissa_live", &router(&1, path), """
    import CaissaWeb.Router

    scope "/" do
      pipe_through :browser

      caissa_live "#{path}"
    end
    """)

    edit("assets/js/app.js", ~s(from "caissa"), &js/1, """
    import * as caissa from "caissa"

    // In the options of the LiveSocket
    params: () => ({_csrf_token: csrfToken, ...caissa.params()}),
    hooks: {...colocatedHooks, ...caissa.hooks},
    """)

    edit("assets/css/app.css", "deps/caissa/lib", &css/1, """
    @source "../../deps/caissa/lib";
    @source "../../lib/my_games";
    """)

    edit(".formatter.exs", ":caissa", &formatter/1, """
    import_deps: [:caissa, :phoenix]
    """)

    # Optional, so nothing is printed when the pattern is not found
    for file <- ["config/dev.exs", "config/runtime.exs"], File.exists?(file) do
      edit(file, "lib/my_games", &live_reload/1, nil)
    end
  end

  defp edit(file, marker, change, manual) do
    content = if File.exists?(file), do: File.read!(file), else: ""

    cond do
      String.contains?(content, marker) ->
        :ok

      updated = change.(content) ->
        File.write!(file, updated)
        Mix.shell().info([:green, "* updating ", :reset, file])

      manual ->
        Mix.shell().info([:yellow, "* please add to ", :reset, file, ":\n\n", indent(manual)])

      true ->
        :ok
    end
  end

  defp config(content) do
    insert_before(content, ~r/^(#[^\n]*\n)*import_config /m, games_config() <> "\n\n")
  end

  defp games_config do
    games = Enum.map_join(Caissa.Games.bundled(), ",\n", &"  #{inspect(&1)}")

    """
    # The games in the lobby, in display order. The first one is the default.
    # Restart the server after changing this list.
    config :caissa, :games, [
    #{games}#{Game.marker()}
    ]\
    """
  end

  defp router(content, path) do
    routes = """

      scope "/" do
        pipe_through :browser

        caissa_live "#{path}"
      end
    """

    # Before the first scope, which comes after the pipelines
    with true <- content =~ ~r/^  pipeline :browser do$/m,
         content when is_binary(content) <-
           insert_after(content, ~r/^  use [\w.]+, :router\n/m, "\n  import CaissaWeb.Router\n") do
      insert_before(content, ~r/^\n  scope /m, routes)
    else
      _ -> nil
    end
  end

  defp js(content) do
    params = "params: {_csrf_token: csrfToken}"
    hooks = "hooks: {...colocatedHooks}"
    import_live = ~r/^import \{LiveSocket\} from "phoenix_live_view"\n/m

    if String.contains?(content, params) and String.contains?(content, hooks) and
         content =~ import_live do
      content
      |> String.replace(params, "params: () => ({_csrf_token: csrfToken, ...caissa.params()})")
      |> String.replace(hooks, "hooks: {...colocatedHooks, ...caissa.hooks}")
      |> String.replace(import_live, ~s(\\0import * as caissa from "caissa"\n))
    end
  end

  defp css(content) do
    insert_after(content, ~r{^@source "\.\./\.\./lib/[^\n]*\n}m, """
    @source "../../lib/my_games";
    @source "../../deps/caissa/lib";
    """)
  end

  defp formatter(content) do
    if String.contains?(content, "import_deps: [") do
      String.replace(content, "import_deps: [", "import_deps: [:caissa, ", global: false)
    end
  end

  # Repeats the line for the router, which matches on every version of phx.new
  defp live_reload(content) do
    with [line] <- Regex.run(~r{^ *~r"lib/\w+_web/router\\\.ex\$"\w*,?\n}m, content) do
      rule = String.replace(line, ~r{lib/\w+_web/router}, "lib/my_games/.*")
      rule = if rule =~ ~r/,\n\z/, do: rule, else: String.replace(rule, "\n", ",\n")
      String.replace(content, line, rule <> line)
    end
  end

  defp insert_before(content, pattern, text) do
    if content =~ pattern, do: Regex.replace(pattern, content, &(text <> &1), global: false)
  end

  defp insert_after(content, pattern, text) do
    if content =~ pattern, do: Regex.replace(pattern, content, &(&1 <> text), global: false)
  end

  defp indent(text), do: String.replace(text, ~r/^(?=.)/m, "    ")
end

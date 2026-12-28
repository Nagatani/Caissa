defmodule Mix.Tasks.Caissa.InstallTest do
  # Changes the working directory and the Mix shell, which are global. CI also installs into
  # an app made by the current mix phx.new
  use ExUnit.Case, async: false

  alias Mix.Tasks.Caissa.Install

  @moduletag :tmp_dir

  @files %{
    ".formatter.exs" => "[import_deps: [:phoenix]]\n",
    "config/config.exs" => """
    import Config

    config :arcade, key: 1

    # Import environment specific config. This must remain at the bottom
    # of this file.
    import_config "other.exs"
    """,
    "config/other.exs" => "import Config\n",
    "config/dev.exs" => """
    [
      ~r"lib/arcade_web/router\\.ex$",
      ~r"lib/arcade_web/live/.*$"
    ]
    """,
    "lib/arcade_web/router.ex" => """
    defmodule ArcadeWeb.Router do
      use ArcadeWeb, :router

      pipeline :browser do
        plug :accepts, ["html"]
      end

      scope "/", ArcadeWeb do
        pipe_through :browser
      end
    end
    """,
    "assets/js/app.js" => """
    import {LiveSocket} from "phoenix_live_view"
    const liveSocket = new LiveSocket("/live", Socket, {
      params: {_csrf_token: csrfToken},
      hooks: {...colocatedHooks},
    })
    """,
    "assets/css/app.css" => """
    @source "../../lib/arcade_web";
    """
  }

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp in_app(tmp_dir, files, fun) do
    File.cd!(tmp_dir, fn ->
      for {path, content} <- files do
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, content)
      end

      fun.()
    end)
  end

  defp install, do: Install.install("arcade", "/play")
  defp contents, do: Map.new(@files, fn {path, _} -> {path, File.read!(path)} end)

  test "edits every file, once", %{tmp_dir: tmp_dir} do
    in_app(tmp_dir, @files, fn ->
      install()
      files = contents()

      assert Config.Reader.read!("config/config.exs")[:caissa][:games] == Caissa.Games.bundled()
      assert files["config/config.exs"] =~ Mix.Tasks.Caissa.Gen.Game.marker()

      assert files["lib/arcade_web/router.ex"] =~ ~s(caissa_live "/play")
      assert {:ok, _} = Code.string_to_quoted(files["lib/arcade_web/router.ex"])

      {[pattern | _], _} = Code.eval_string(files["config/dev.exs"])
      assert "lib/my_games/chess/board.ex" =~ pattern

      assert files[".formatter.exs"] =~ "[:caissa, :phoenix]"
      assert files["assets/css/app.css"] =~ ~s(@source "../../deps/caissa/lib";)
      assert files["assets/js/app.js"] =~ ~s(import * as caissa from "caissa")
      assert files["assets/js/app.js"] =~ "...caissa.params()"

      install()
      assert contents() == files
    end)
  end

  test "explains changes it cannot make", %{tmp_dir: tmp_dir} do
    in_app(tmp_dir, %{"assets/js/app.js" => "// custom\n"}, fn ->
      install()
      assert File.read!("assets/js/app.js") == "// custom\n"
      assert Path.wildcard("**/*") -- ["assets", "assets/js", "assets/js/app.js"] == []

      for _file <- 1..5 do
        assert_received {:mix_shell, :info, [message]}
        assert message =~ "please add to"
      end
    end)
  end
end

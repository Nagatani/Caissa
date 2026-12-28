defmodule Mix.Tasks.Caissa.Gen.GameTest do
  # Changes the working directory and the Mix shell, which are global
  use CaissaWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Caissa.Room.Manager
  alias Mix.Tasks.Caissa.Gen.Game

  @moduletag :tmp_dir

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  # Returns the ID and module of a game generated and compiled in the temporary directory
  defp generate(tmp_dir, players) do
    id = "generated_#{System.unique_integer([:positive])}"

    File.cd!(tmp_dir, fn ->
      Game.run([id, "--players", players])
      assert File.exists?("test/my_games/#{id}_test.exs")
      assert File.exists?("lib/my_games/#{id}/board.css")

      [module, _board] =
        for file <- ["game", "board"] do
          source = File.read!("lib/my_games/#{id}/#{file}.ex")
          assert source == IO.iodata_to_binary([Code.format_string!(source), "\n"])
          [{module, _binary}] = Code.compile_string(source, "lib/my_games/#{id}/#{file}.ex")
          module
        end

      {id, module}
    end)
  end

  for players <- ["2..4", "2", "1..3"] do
    test "generates a game that passes the conformance check for #{players} players", context do
      {id, module} = generate(context.tmp_dir, unquote(players))
      assert module.metadata().id == id
      Caissa.GameConformance.check(module)
    end
  end

  test "the generated game can be played in the browser", %{conn: conn, tmp_dir: tmp_dir} do
    {id, module} = generate(tmp_dir, "2")
    assert Module.concat(module, Board).__css__() =~ ".scores"
    {:ok, room_id} = Manager.create_room(game_module: module)
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, first, _html} = live(conn, ~p"/rooms/#{room_id}?name=First")
    {:ok, second, _html} = live(conn, ~p"/rooms/#{room_id}?name=Second")

    first |> element("#add-3") |> render_click()
    assert has_element?(second, "##{String.replace(id, "_", "-")}-board li", "3")
    assert has_element?(first, "#add-3[disabled]")
    refute has_element?(second, "#add-3[disabled]")
  end

  test "registers the game once in config/config.exs", %{tmp_dir: tmp_dir} do
    config = File.read!("server/config/config.exs")
    assert config =~ Game.marker()

    File.cd!(tmp_dir, fn ->
      File.mkdir_p!("config")
      [start] = Regex.run(~r/import Config\n/, config)
      [games] = Regex.run(~r/^config :caissa, :games, \[.*?^\]/ms, config)
      File.write!("config/config.exs", start <> games)
      Game.run(["first_game"])
      Game.run(["second_game"])

      [caissa: [games: list]] = Config.Reader.read!("config/config.exs")
      assert list == Caissa.Games.bundled() ++ [MyGames.FirstGame, MyGames.SecondGame]

      File.rm_rf!("lib")
      File.rm_rf!("test")
      Game.run(["second_game"])
      assert [caissa: [games: ^list]] = Config.Reader.read!("config/config.exs")
    end)
  end

  test "rejects invalid arguments without creating files", %{tmp_dir: tmp_dir} do
    File.cd!(tmp_dir, fn ->
      for args <- [[], ["Bad-Id"], ["../escape"], ["ok", "--players", "4..2"]] do
        assert_raise Mix.Error, fn -> Game.run(args) end
      end

      assert File.ls!(".") == []
    end)
  end
end

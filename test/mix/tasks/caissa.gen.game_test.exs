defmodule Mix.Tasks.Caissa.Gen.GameTest do
  # Changes the working directory and the Mix shell, which are global
  use ExUnit.Case, async: false

  alias Mix.Tasks.Caissa.Gen.Game

  @moduletag :tmp_dir

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  for players <- ["2..4", "2", "1..3"] do
    test "generates a formatted game that passes the conformance check for #{players} players",
         %{tmp_dir: tmp_dir} do
      id = "generated_#{System.unique_integer([:positive])}"

      File.cd!(tmp_dir, fn ->
        Game.run([id, "--players", unquote(players)])
        assert File.exists?("test/caissa/games/#{id}_test.exs")

        source = File.read!("lib/caissa/games/#{id}.ex")
        assert source == IO.iodata_to_binary([Code.format_string!(source), "\n"])

        [{module, _binary}] = Code.compile_string(source)
        assert module.metadata().id == id

        Caissa.GameConformance.check(module, fn _state, _player_id ->
          %{"type" => "add", "points" => Enum.random(1..3)}
        end)
      end)
    end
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

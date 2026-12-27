defmodule Caissa.GamesTest do
  # Changes the configured games
  use ExUnit.Case, async: false

  alias Caissa.Games
  alias Caissa.Support.SecretGame

  setup do
    games = Games.list_games()
    on_exit(fn -> Application.put_env(:caissa, :games, games) end)
  end

  defp configure(games), do: Application.put_env(:caissa, :games, games)

  test "the bundled configuration is valid and starts with the default game" do
    assert Games.validate!() == :ok
    assert Games.default_game() == Games.TicTacToe
  end

  test "configured games can be found by ID" do
    configure([SecretGame])
    assert Games.fetch_module(Games.metadata(SecretGame).id) == {:ok, SecretGame}
    assert Games.fetch_module("tic_tac_toe") == {:error, :unknown_game}
  end

  test "explains configuration mistakes" do
    for {games, message} <- [
          {[MyGames.Misspelled], ~r/MyGames.Misspelled .* does not define init_state/},
          {[Games.Chess, Games.Chess], ~r/more than one game .* chess/},
          {[], ~r/must list a game/}
        ] do
      configure(games)
      assert_raise ArgumentError, message, fn -> Games.validate!() end
    end
  end
end

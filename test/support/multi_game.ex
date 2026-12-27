defmodule Caissa.Support.MultiGame do
  @moduledoc """
  Minimal 2-4 player game for room tests. Turns rotate, and leavers are skipped.
  """

  @behaviour Caissa.Game.Behaviour

  @impl true
  def valid_players_count, do: 2..4

  @impl true
  def init_state(%{players: players}), do: %{order: Enum.map(players, & &1.id), winner: nil}

  @impl true
  def handle_action(_state, _player_id, :crash), do: raise("crash in game rules")
  def handle_action(_state, _player_id, :exit), do: exit(:oops)
  def handle_action(_state, _player_id, :invalid_return), do: :oops
  def handle_action(state, player_id, :win), do: {:ok, %{state | winner: player_id}}

  def handle_action(%{order: [player_id | rest]} = state, player_id, :pass) do
    {:ok, %{state | order: rest ++ [player_id]}}
  end

  def handle_action(_state, _player_id, _action), do: {:error, :not_your_turn}

  @impl true
  def handle_player_left(state, player_id) do
    case List.delete(state.order, player_id) do
      [last] -> {:ok, %{state | order: [last], winner: last}}
      order -> {:ok, %{state | order: order}}
    end
  end

  @impl true
  def check_status(%{winner: nil}), do: :ongoing
  def check_status(%{winner: winner}), do: {:winner, winner}
end

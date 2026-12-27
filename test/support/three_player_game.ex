defmodule Caissa.Support.ThreePlayerGame do
  @moduledoc "Three-player game without the optional `handle_player_left/2` callback."

  @behaviour Caissa.Game.Behaviour

  @impl true
  def valid_players_count, do: [3]

  @impl true
  def init_state(_options), do: %{}

  @impl true
  def handle_action(state, _player_id, _action), do: {:ok, state}

  @impl true
  def check_status(_state), do: :ongoing
end

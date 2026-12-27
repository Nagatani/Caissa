defmodule Caissa.Support.BrokenBotGame do
  @moduledoc "Two-player game whose bot only offers an action the rules reject."

  @behaviour Caissa.Game.Behaviour

  @impl true
  def valid_players_count, do: 2..2

  @impl true
  def init_state(%{players: [_human, bot]}), do: %{current_turn: bot.id}

  @impl true
  def handle_action(_state, _player_id, _action), do: {:error, :illegal_move}

  @impl true
  def check_status(_state), do: :ongoing

  @impl true
  def bot_actions(_state, _player_id), do: [:nonsense]
end

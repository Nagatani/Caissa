defmodule Caissa.Support.SubstituteGame do
  @moduledoc """
  Endless 2-3 player turn-based game that lets bots stand in for disconnected players.
  `:win` ends it, and `:break_bot` makes the bot's suggestions invalid.
  """

  @behaviour Caissa.Game.Behaviour

  alias Caissa.Game.Helpers

  @impl true
  def valid_players_count, do: 2..3

  @impl true
  def disconnect_policy, do: :bot

  @impl true
  def init_state(options) do
    [first | _] = order = Helpers.player_ids(options)
    %{order: order, current_turn: first, moves: [], winner: nil, bot_action: :step}
  end

  @impl true
  def handle_action(state, _player_id, :break_bot), do: {:ok, %{state | bot_action: :nonsense}}

  def handle_action(%{current_turn: id} = state, id, :step) do
    {:ok,
     %{state | current_turn: Helpers.next_player(state.order, id), moves: [id | state.moves]}}
  end

  def handle_action(state, player_id, :win), do: {:ok, %{state | winner: player_id}}
  def handle_action(_state, _player_id, _action), do: {:error, :invalid_action}

  @impl true
  def check_status(%{winner: nil}), do: :ongoing
  def check_status(%{winner: winner}), do: {:winner, winner}

  @impl true
  def bot_actions(state, _player_id), do: [state.bot_action]
end

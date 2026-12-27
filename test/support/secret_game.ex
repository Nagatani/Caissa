defmodule Caissa.Support.SecretGame do
  @moduledoc """
  Simultaneous 2-3 player game for room tests: everyone secretly picks a number, and
  picks are revealed once all are in or the timer runs out. Higher numbers rank first.
  """

  @behaviour Caissa.Game.Behaviour

  @impl true
  def valid_players_count, do: 2..3

  @impl true
  def init_state(%{players: players}) do
    picks = Map.new(players, &{&1.id, nil})
    {:ok, %{picks: picks, revealed?: false}, [{:timer, :round, 150}]}
  end

  @impl true
  def handle_action(state, _player_id, :extend), do: {:ok, state, [{:timer, :round, 60_000}]}
  def handle_action(state, _player_id, :cancel), do: {:ok, state, [{:cancel_timer, :round}]}
  def handle_action(state, _player_id, :break), do: {:ok, %{state | picks: :broken}}
  def handle_action(state, _player_id, :bad_effect), do: {:ok, state, [{:timer, :round, -1}]}

  def handle_action(state, player_id, {:pick, number}) do
    state = put_in(state.picks[player_id], number)
    {:ok, %{state | revealed?: active_players(state) == []}}
  end

  @impl true
  def handle_timeout(%{picks: %{}} = state, :round), do: {:ok, %{state | revealed?: true}}

  @impl true
  def active_players(state), do: for({id, nil} <- state.picks, do: id)

  @impl true
  def view_state(%{revealed?: true} = state, _viewer), do: state

  def view_state(state, viewer) do
    hidden =
      Map.new(state.picks, fn {id, pick} ->
        {id, if(id == viewer or is_nil(pick), do: pick, else: :hidden)}
      end)

    %{state | picks: hidden}
  end

  @impl true
  def check_status(%{revealed?: false}), do: :ongoing

  def check_status(%{picks: picks}) do
    rankings =
      picks
      |> Enum.group_by(fn {_id, pick} -> pick || 0 end, fn {id, _pick} -> id end)
      |> Enum.sort_by(fn {pick, _ids} -> pick end, :desc)
      |> Enum.map(fn {_pick, ids} -> ids end)

    {:finished, %{rankings: rankings}}
  end
end

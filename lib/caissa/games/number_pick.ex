defmodule Caissa.Games.NumberPick do
  @moduledoc """
  A simultaneous number picking game for 3-6 players, and the reference for games where
  everyone acts at once with hidden information.

  ## Rules

    * Each round everyone secretly picks a number from 1 to the starting player count plus one.
    * Picks are revealed together. A number chosen by exactly one player scores its value;
      a number chosen by several players scores nothing.
    * Not picking within the time limit scores nothing.
    * After five rounds, players are ranked by total score.

  ## Multiplayer handling

    * A round ends as soon as everyone has picked, or when the `:round` timer expires.
    * `view_state/2` hides other players' picks until they are revealed.
    * A bot takes over for a player who disconnects.
    * Leavers are removed from play and rank below everyone else, the earliest last.
  """

  @behaviour Caissa.Game.Behaviour

  alias Caissa.Game.Helpers

  @rounds 5
  @round_ms :timer.seconds(20)
  @reveal_ms :timer.seconds(5)

  @impl true
  def metadata do
    %{
      id: "number_pick",
      name: "Number Pick (数字選び)",
      description: "3〜6人が同時に数字を選び、誰ともかぶらなければその数字が得点になる心理戦"
    }
  end

  @impl true
  def valid_players_count, do: 3..6

  @impl true
  def init_state(options) do
    order = Helpers.player_ids(options)

    state = %{
      phase: :picking,
      round: 1,
      rounds: @rounds,
      max_number: length(order) + 1,
      order: order,
      picks: %{},
      gains: %{},
      scores: Map.new(order, &{&1, 0}),
      left: []
    }

    {:ok, state, round_timer()}
  end

  @impl true
  def handle_action(%{phase: :picking} = state, player_id, {:pick, number}) do
    cond do
      player_id not in state.order ->
        {:error, :not_a_player}

      not is_integer(number) or number < 1 or number > state.max_number ->
        {:error, :invalid_number}

      Map.has_key?(state.picks, player_id) ->
        {:error, :already_picked}

      true ->
        reveal_when_complete(put_in(state.picks[player_id], number))
    end
  end

  def handle_action(_state, _player_id, {:pick, _number}), do: {:error, :round_closed}
  def handle_action(_state, _player_id, _action), do: {:error, :invalid_action}

  @impl true
  def handle_timeout(state, :round), do: reveal(state)

  def handle_timeout(state, :reveal) do
    {:ok, %{state | phase: :picking, round: state.round + 1, picks: %{}, gains: %{}},
     round_timer()}
  end

  @impl true
  def handle_player_left(state, player_id) do
    state = %{
      state
      | order: List.delete(state.order, player_id),
        picks: Map.delete(state.picks, player_id),
        left: [player_id | state.left]
    }

    cond do
      match?([_], state.order) -> {:ok, %{state | phase: :over}}
      state.phase == :picking -> reveal_when_complete(state)
      true -> {:ok, state}
    end
  end

  @impl true
  def active_players(%{phase: :picking} = state) do
    Enum.reject(state.order, &Map.has_key?(state.picks, &1))
  end

  def active_players(_state), do: []

  @impl true
  def view_state(%{phase: :picking} = state, viewer) do
    picks =
      Map.new(state.picks, fn {player_id, number} ->
        {player_id, if(player_id == viewer, do: number, else: :hidden)}
      end)

    %{state | picks: picks}
  end

  def view_state(state, _viewer), do: state

  @impl true
  def check_status(%{phase: :over} = state) do
    Helpers.rank_by_score(state.order, state.scores, state.left)
  end

  def check_status(_state), do: :ongoing

  # Skipping or removing one player would affect everyone else's match
  @impl true
  def disconnect_policy, do: :bot

  @impl true
  def bot_actions(state, _player_id) do
    Enum.map(1..state.max_number, &{:pick, &1})
  end

  @impl true
  def serialize_state(state), do: Map.delete(state, :left)

  @impl true
  def parse_action(%{"type" => "pick", "number" => number}) when is_integer(number) do
    {:ok, {:pick, number}}
  end

  def parse_action(_payload), do: {:error, :invalid_action}

  defp round_timer, do: [{:timer, :round, @round_ms}]

  defp reveal_when_complete(state) do
    if active_players(state) == [], do: reveal(state), else: {:ok, state}
  end

  defp reveal(state) do
    counts = state.picks |> Map.values() |> Enum.frequencies()

    gains =
      Map.new(state.order, fn player_id ->
        number = state.picks[player_id]
        {player_id, if(number && counts[number] == 1, do: number, else: 0)}
      end)

    state = %{
      state
      | gains: gains,
        scores: Map.merge(state.scores, gains, fn _id, score, gain -> score + gain end)
    }

    if state.round == state.rounds do
      {:ok, %{state | phase: :over}}
    else
      {:ok, %{state | phase: :reveal}, [{:cancel_timer, :round}, {:timer, :reveal, @reveal_ms}]}
    end
  end
end

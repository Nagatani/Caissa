defmodule Caissa.GameConformance do
  @moduledoc """
  Plays random matches to check that a game module keeps the promises the room engine
  relies on.

      test "random matches are well behaved" do
        Caissa.GameConformance.check(MyGame, fn state, _player_id ->
          %{"type" => "place", "position" => Enum.random(state.valid_moves)}
        end)
      end

  The function returns a valid JSON action for a player who can act. Without it, actions
  come from the game's `bot_actions/2`. Time limits also
  expire and players also leave at random, when the game supports it. After every step:

    * the state can be sent as JSON to every player and to spectators
    * the result is valid, and rankings list every player exactly once
    * someone can act or a timer is running, so the match cannot get stuck
    * actions offered to bots by `bot_actions/2` are accepted
    * people who are not playing, and malformed actions, are rejected without raising
  """

  import ExUnit.Assertions

  alias Caissa.Games

  @max_steps 2_000

  @type choose :: (Caissa.Game.Behaviour.game_state(), String.t() -> map())

  @spec check(module(), choose() | nil, keyword()) :: :ok
  def check(game, choose \\ nil, opts \\ []) do
    if choose == nil and not Games.supports_bots?(game) do
      flunk("#{inspect(game)} needs bot_actions/2, or pass a function choosing actions")
    end

    {min, max} = Games.player_bounds(game)

    for count <- min..max, Games.valid_player_count?(game, count) do
      for _match <- 1..Keyword.get(opts, :matches, 10), do: play(game, choose, count)
    end

    :ok
  end

  defp play(game, choose, count) do
    ids = for n <- 1..count, do: "player-#{n}"
    players = for id <- ids, do: %{id: id, name: id, role: nil}

    {state, effects} =
      case game.init_state(%{players: players}) do
        {:ok, state, effects} -> {state, effects}
        state -> {state, []}
      end

    match = %{
      game: game,
      choose: choose,
      ids: ids,
      seated: ids,
      state: state,
      timers: apply_effects(MapSet.new(), effects)
    }

    step(match, @max_steps)
  end

  defp step(match, 0), do: flunk("#{inspect(match.game)} did not finish in #{@max_steps} steps")

  defp step(match, steps_left) do
    check_views(match)

    case match.game.check_status(match.state) do
      :ongoing ->
        check_rejections(match)
        match |> advance() |> step(steps_left - 1)

      result ->
        check_result(result, match.ids)
    end
  end

  defp advance(match) do
    active = active_players(match)
    timers = MapSet.to_list(match.timers)

    assert active != [] or timers != [],
           "nobody can act and no timer is running: #{inspect(match.state)}"

    assert active -- match.seated == [], "someone who left can still act: #{inspect(active)}"

    cond do
      can_leave?(match) and :rand.uniform(50) == 1 ->
        leaver = Enum.random(match.seated)
        match = %{match | seated: List.delete(match.seated, leaver)}
        apply_transition(match, match.game.handle_player_left(match.state, leaver))

      active == [] or (timers != [] and :rand.uniform(20) == 1) ->
        name = Enum.random(timers)
        match = %{match | timers: MapSet.delete(match.timers, name)}
        apply_transition(match, match.game.handle_timeout(match.state, name))

      true ->
        player_id = Enum.random(active)
        action = choose_action(match, player_id)
        check_bot_actions(match, player_id)
        apply_transition(match, match.game.handle_action(match.state, player_id, action))
    end
  end

  defp choose_action(%{choose: nil} = match, player_id) do
    Enum.random(match.game.bot_actions(player_view(match, player_id), player_id))
  end

  # Clients send JSON, so check the payload survives the trip
  defp choose_action(match, player_id) do
    payload = match.choose.(match.state, player_id)
    {:ok, action} = payload |> Jason.encode!() |> Jason.decode!() |> match.game.parse_action()
    action
  end

  defp player_view(match, player_id) do
    Games.view(%{game_module: match.game, game_state: match.state}, player_id).game_state
  end

  defp check_bot_actions(match, player_id) do
    if Games.supports_bots?(match.game) do
      actions = match.game.bot_actions(player_view(match, player_id), player_id)
      assert actions != []

      # A sample per step covers many over a match, and keeps large games fast
      for action <- Enum.take_random(actions, 5) do
        result = match.game.handle_action(match.state, player_id, action)
        assert elem(result, 0) == :ok, "#{inspect(action)} was rejected: #{inspect(result)}"
      end
    end
  end

  defp can_leave?(match) do
    length(match.seated) > 1 and Games.implements?(match.game, :handle_player_left, 2)
  end

  defp apply_transition(match, {:ok, state}), do: %{match | state: state}

  defp apply_transition(match, {:ok, state, effects}) do
    %{match | state: state, timers: apply_effects(match.timers, effects)}
  end

  defp apply_transition(match, other) do
    flunk("unexpected return value #{inspect(other)} for state #{inspect(match.state)}")
  end

  defp apply_effects(timers, effects) do
    Enum.reduce(effects, timers, fn
      {:timer, name, ms}, timers when is_atom(name) and is_integer(ms) and ms > 0 ->
        MapSet.put(timers, name)

      {:cancel_timer, name}, timers when is_atom(name) ->
        MapSet.delete(timers, name)
    end)
  end

  defp active_players(match) do
    Games.active_players(%{status: :playing, game_module: match.game, game_state: match.state})
  end

  defp check_views(match) do
    for viewer <- [:spectator | match.ids] do
      view = Games.view(%{game_module: match.game, game_state: match.state}, viewer)
      assert {:ok, _json} = view.game_state |> match.game.serialize_state() |> Jason.encode()
    end
  end

  defp check_rejections(match) do
    if player_id = List.first(active_players(match)) do
      action = choose_action(match, player_id)
      assert {:error, _reason} = match.game.handle_action(match.state, "stranger", action)
    end

    for payload <- [%{}, %{"type" => "no-such-action"}, %{"type" => nil}] do
      assert {:error, _reason} = match.game.parse_action(payload)
    end
  end

  defp check_result(:draw, _ids), do: :ok
  defp check_result({:winner, id}, ids), do: assert(id in ids)

  defp check_result({:finished, %{rankings: rankings}}, ids) do
    assert Enum.sort(List.flatten(rankings)) == Enum.sort(ids)
    refute [] in rankings
  end
end

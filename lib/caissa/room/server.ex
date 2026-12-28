defmodule Caissa.Room.Server do
  @moduledoc """
  State machine representing a single game room (`1 room = 1 process`).

  The `:gen_statem` state is the room status:

      :waiting -> :playing -> :finished -> :playing (rematch)

  ## Seats and connections

  A player owns a *seat*; the LiveView or Channel process showing the room is only a
  *connection* to it. Joining with a `:connection` pid monitors that process. When a
  seat has no connection left, it is kept for `:disconnect_timeout_ms` so the player can
  come back after a reload or a network drop. After that the seat is vacated. During a
  match it is forfeited, or played by a bot until the player returns, depending on the
  game's `disconnect_policy/0`.

  ## Bots

  The host can fill seats with bots (see `Caissa.Room.Bot`) between matches. Bots are
  ordinary connections to their seat, but a bot never hosts, and a room with only bots left
  counts as empty.

  ## Failures

  Exceptions raised by a game module are caught and returned as `{:error, :game_error}`,
  leaving the last valid state in place. Rooms are `restart: :temporary`: a restarted
  room would have lost its match anyway, and restarts count towards the supervisor's
  limit, which would eventually take unrelated rooms down.

  ## Restarts of the server

  With `config :caissa, :rooms_dir`, every change is also saved by `Caissa.Room.Store`. A
  restored room treats its players as disconnected, so they have `:disconnect_timeout_ms` to
  come back, and starts their bots again. Timers of the game go on from the last change.
  """

  @behaviour :gen_statem

  require Logger

  alias Caissa.Games
  alias Caissa.Room.Bot
  alias Caissa.Room.OwnerRegistry
  alias Caissa.Room.Registry, as: RoomRegistry
  alias Caissa.Room.Store

  @default_idle_timeout_ms :timer.minutes(30)
  @default_empty_timeout_ms :timer.minutes(5)
  @default_disconnect_timeout_ms :timer.minutes(1)
  @call_timeout_ms 5_000
  @pubsub Caissa.PubSub

  defstruct [
    :room_id,
    :game_module,
    :game_state,
    :created_at,
    :idle_timeout_ms,
    :empty_timeout_ms,
    :disconnect_timeout_ms,
    players: [],
    connections: %{},
    timers: %{},
    game_result: nil
  ]

  @type status :: :waiting | :playing | :finished

  @typedoc """
  `:left` players gave up their seat during or after a match. They stay listed until the
  next match so results can still show their name. `:substituted` players are away, with a
  bot playing for them.
  """
  @type presence :: :connected | :disconnected | :substituted | :left

  @type player :: %{
          id: String.t(),
          name: String.t(),
          role: atom(),
          presence: presence(),
          bot?: boolean(),
          joined_at: DateTime.t()
        }

  @type snapshot :: %{
          room_id: String.t(),
          game_module: module(),
          game_metadata: map(),
          players: [player()],
          host_id: String.t() | nil,
          can_start: boolean(),
          max_players: pos_integer(),
          min_players: pos_integer(),
          game_state: term(),
          status: status(),
          game_result: Caissa.Game.Behaviour.status() | :aborted | nil,
          timers: %{Caissa.Game.Behaviour.timer_name() => DateTime.t()},
          created_at: DateTime.t()
        }

  # Client API

  def child_spec(opts) do
    %{id: __MODULE__, start: {__MODULE__, :start_link, [opts]}, restart: :temporary}
  end

  def start_link(opts) when is_list(opts) do
    room_id = Keyword.fetch!(opts, :room_id)
    :gen_statem.start_link(RoomRegistry.via_tuple(room_id), __MODULE__, opts, [])
  end

  @spec get_state(String.t() | pid()) :: snapshot()
  def get_state(room_or_pid), do: call(room_or_pid, :get_state)

  @doc """
  Seats a player, or reconnects them if they already have a seat.

  An empty name keeps the current name when reconnecting.
  """
  @spec join(String.t() | pid(), %{id: String.t(), name: String.t()}, pid() | nil) ::
          {:ok, snapshot()} | {:error, atom()}
  def join(room_or_pid, %{id: _id, name: _name} = player, connection \\ nil) do
    call(room_or_pid, {:join, player, connection})
  end

  @doc """
  Gives up a seat. During a match this forfeits the game.
  """
  @spec leave(String.t() | pid(), String.t()) :: {:ok, snapshot()} | {:error, atom()}
  def leave(room_or_pid, player_id), do: call(room_or_pid, {:leave, player_id})

  @doc """
  Starts the match before the room is full. Only the host can do this.
  """
  @spec start_game(String.t() | pid(), String.t()) :: {:ok, snapshot()} | {:error, atom()}
  def start_game(room_or_pid, player_id), do: call(room_or_pid, {:start, player_id})

  @doc """
  Seats a bot. Only the host can do this, and not during a match.
  """
  @spec add_bot(String.t() | pid(), String.t()) :: {:ok, snapshot()} | {:error, atom()}
  def add_bot(room_or_pid, host_id), do: call(room_or_pid, {:add_bot, host_id})

  @doc """
  Removes a bot. Only the host can do this, and not during a match.
  """
  @spec remove_bot(String.t() | pid(), String.t(), String.t()) ::
          {:ok, snapshot()} | {:error, atom()}
  def remove_bot(room_or_pid, host_id, bot_id) do
    call(room_or_pid, {:remove_bot, host_id, bot_id})
  end

  @spec perform_action(String.t() | pid(), String.t(), term(), keyword()) ::
          {:ok, snapshot()} | {:error, atom() | String.t()}
  def perform_action(room_or_pid, player_id, action, opts \\ []) do
    if Keyword.get(opts, :substitute, false),
      do: call(room_or_pid, {:substitute_action, player_id, action}),
      else: call(room_or_pid, {:action, player_id, action})
  end

  @spec reset(String.t() | pid(), String.t()) :: {:ok, snapshot()} | {:error, atom()}
  def reset(room_or_pid, player_id), do: call(room_or_pid, {:reset, player_id})

  @doc """
  Returns the internal PubSub topic for a specific room.

  The `caissa:` prefix keeps it distinct from the `"room:<id>"` Phoenix Channel topic.
  Channel processes are subscribed to their own topic automatically, so sharing the
  name on the same PubSub server would deliver every update twice.
  """
  @spec room_topic(String.t()) :: String.t()
  def room_topic(room_id), do: "caissa:room:#{room_id}"

  @doc """
  Returns the internal PubSub topic for lobby-wide room updates.

  See `room_topic/1` for why it differs from the `"lobby"` Channel topic.
  """
  @spec lobby_topic() :: String.t()
  def lobby_topic, do: "caissa:lobby"

  # State machine callbacks

  @impl true
  def callback_mode, do: :handle_event_function

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :restore) do
      {:ok, saved} -> restore(saved)
      :error -> open(opts)
    end
  end

  defp open(opts) do
    idle_timeout_ms = Keyword.get(opts, :idle_timeout_ms, @default_idle_timeout_ms)
    OwnerRegistry.register(Keyword.get(opts, :owner))

    data = %__MODULE__{
      room_id: Keyword.fetch!(opts, :room_id),
      game_module: Keyword.get(opts, :game_module, Games.default_game()),
      created_at: DateTime.utc_now(),
      idle_timeout_ms: idle_timeout_ms,
      empty_timeout_ms:
        Keyword.get(opts, :empty_timeout_ms, default_empty_timeout(idle_timeout_ms)),
      disconnect_timeout_ms:
        Keyword.get(opts, :disconnect_timeout_ms, @default_disconnect_timeout_ms)
    }

    data =
      opts
      |> Keyword.get(:initial_players, [])
      |> Enum.reduce(data, fn player, data ->
        case take_seat(:waiting, data, player) do
          {:ok, data} -> data
          {:error, _reason} -> data
        end
      end)

    {status, data, actions} = start_if_full(:waiting, data)
    save(status, data)
    RoomRegistry.put_snapshot(to_snapshot(status, data))
    broadcast_lobby(status, data)
    {:ok, status, data, [idle_timer(data) | actions]}
  end

  defp restore(%{room: room, saved_at: saved_at}) do
    {status, room} = Map.pop!(room, :status)
    {connected, room} = Map.pop!(room, :connected)

    {data, seat_timers} =
      __MODULE__
      |> struct!(room)
      |> restore_seats(connected)

    {data, game_timers} = restore_timers(data, saved_at)

    # Also what the bots are waiting for
    publish(status, data)
    broadcast_lobby(status, data)
    {:ok, status, data, [idle_timer(data) | seat_timers ++ game_timers]}
  end

  # Seats taken without a connection never had one to lose
  defp restore_seats(data, connected) do
    Enum.reduce(active_players(data), {data, []}, fn player, {data, timers} ->
      cond do
        player.bot? ->
          restore_bot(data, timers, player.id, :owner)

        player.presence == :substituted ->
          restore_bot(data, timers, player.id, :substitute)

        player.presence == :disconnected or player.id in connected ->
          {data, timer} = await_return(data, player.id)
          {data, [timer | timers]}

        true ->
          {data, timers}
      end
    end)
  end

  defp restore_bot(data, timers, player_id, mode) do
    case Bot.start(data.room_id, player_id, mode) do
      {:ok, pid} ->
        presence = if mode == :owner, do: :connected, else: :substituted
        data = update_player(data, player_id, &%{&1 | presence: presence})
        {put_in(data.connections[Process.monitor(pid)], player_id), timers}

      {:error, _reason} ->
        {data, timer} = await_return(data, player_id)
        {data, [timer | timers]}
    end
  end

  # The time the server was down does not count
  defp restore_timers(data, saved_at) do
    now = DateTime.utc_now()

    {actions, timers} =
      Enum.map_reduce(data.timers, %{}, fn {name, expires_at}, timers ->
        ms = max(DateTime.diff(expires_at, saved_at, :millisecond), 1)

        {{{:timeout, {:game, name}}, ms, :expired},
         Map.put(timers, name, DateTime.add(now, ms, :millisecond))}
      end)

    {%{data | timers: timers}, actions}
  end

  @impl true
  def handle_event({:call, from}, :get_state, status, data) do
    {:keep_state_and_data, [{:reply, from, to_snapshot(status, data)}]}
  end

  def handle_event({:call, from}, {:join, player, connection}, status, data) do
    case take_seat(status, data, player) do
      {:ok, data} ->
        {status, data, actions} = start_if_full(status, connect(data, player.id, connection))
        commit(from, status, data, [{{:timeout, {:seat, player.id}}, :cancel} | actions])

      {:error, reason} ->
        reply_error(from, reason)
    end
  end

  def handle_event({:call, from}, {:leave, player_id}, status, data) do
    if seated?(data, player_id) do
      {status, data, actions} = vacate_seat(status, data, player_id)
      commit(from, status, data, [{{:timeout, {:seat, player_id}}, :cancel} | actions])
    else
      reply_error(from, :not_a_player)
    end
  end

  def handle_event({:call, from}, {:start, player_id}, :waiting, data) do
    cond do
      host_id(data) != player_id -> reply_error(from, :not_host)
      not enough_players?(data) -> reply_error(from, :not_enough_players)
      true -> begin_match(from, data)
    end
  end

  def handle_event({:call, from}, {:start, _player_id}, _status, _data) do
    reply_error(from, :game_already_started)
  end

  def handle_event({:call, from}, {:add_bot, host_id}, status, data) do
    bot = %{id: generate_bot_id(), name: bot_name(data), bot?: true}

    with :ok <- check_bot_change(status, data, host_id),
         :ok <- check_bot_support(data),
         {:ok, data} <- take_seat(status, data, bot),
         {:ok, pid} <- Bot.start(data.room_id, bot.id, :owner) do
      {status, data, actions} = start_if_full(status, connect(data, bot.id, pid))
      commit(from, status, data, actions)
    else
      {:error, reason} when is_atom(reason) -> reply_error(from, reason)
      {:error, _reason} -> reply_error(from, :bot_unavailable)
    end
  end

  # The bot process stops by itself once it sees that its seat is gone
  def handle_event({:call, from}, {:remove_bot, host_id, bot_id}, status, data) do
    with :ok <- check_bot_change(status, data, host_id),
         true <- seated?(data, bot_id) and bot?(data, bot_id) do
      {status, data, actions} = vacate_seat(status, data, bot_id)
      commit(from, status, data, [{{:timeout, {:seat, bot_id}}, :cancel} | actions])
    else
      false -> reply_error(from, :not_a_bot)
      {:error, reason} -> reply_error(from, reason)
    end
  end

  def handle_event({:call, from}, {:reset, player_id}, :finished, data) do
    cond do
      not seated?(data, player_id) -> reply_error(from, :not_a_player)
      not enough_players?(data) -> reply_error(from, :not_enough_players)
      true -> begin_match(from, data)
    end
  end

  def handle_event({:call, from}, {:reset, _player_id}, _status, _data) do
    reply_error(from, :game_not_finished)
  end

  # The player may have returned while the bot's request was on its way
  def handle_event({:call, from}, {:substitute_action, player_id, action}, status, data) do
    if substituted?(data, player_id) do
      handle_event({:call, from}, {:action, player_id, action}, status, data)
    else
      reply_error(from, :seat_taken_back)
    end
  end

  def handle_event({:call, from}, {:action, player_id, action}, :playing, data) do
    with true <- seated?(data, player_id),
         {:ok, status, data, actions} <-
           advance_game(data, & &1.handle_action(data.game_state, player_id, action)) do
      commit(from, status, data, actions,
        lobby?: status != :playing,
        activity?: Enum.any?(humans(data), &(&1.id == player_id))
      )
    else
      false -> reply_error(from, :not_a_player)
      {:error, reason} -> reply_error(from, reason)
    end
  end

  def handle_event({:call, from}, {:action, _player_id, _action}, :waiting, _data) do
    reply_error(from, :game_not_started)
  end

  def handle_event({:call, from}, {:action, _player_id, _action}, :finished, _data) do
    reply_error(from, :game_already_finished)
  end

  # A connection process ended: keep the seat for a while so the player can come back
  def handle_event(:info, {:DOWN, ref, :process, _pid, _reason}, status, data) do
    {player_id, connections} = Map.pop(data.connections, ref)
    data = %{data | connections: connections}

    cond do
      not seated?(data, player_id) or player_id in Map.values(connections) ->
        {:keep_state, data}

      # The bot standing in has crashed, and another one would do the same
      substituted?(data, player_id) ->
        give_up_seat(status, data, player_id)

      true ->
        {data, timer} = await_return(data, player_id)
        publish(status, data)
        {:keep_state, data, [timer]}
    end
  end

  def handle_event(:info, _message, _status, _data), do: :keep_state_and_data

  def handle_event({:timeout, {:seat, player_id}}, :expired, status, data) do
    with :playing <- status,
         false <- bot?(data, player_id),
         :bot <- Games.disconnect_policy(data.game_module),
         {:ok, pid} <- Bot.start(data.room_id, player_id, :substitute) do
      data = update_player(data, player_id, &%{&1 | presence: :substituted})
      data = put_in(data.connections[Process.monitor(pid)], player_id)
      player_gone(status, data, [])
    else
      _ -> give_up_seat(status, data, player_id)
    end
  end

  # Does not count as activity either: a game advancing on timers alone must still close
  def handle_event({:timeout, {:game, name}}, :expired, :playing, data) do
    data = %{data | timers: Map.delete(data.timers, name)}

    {status, data, actions} =
      case advance_game(data, & &1.handle_timeout(data.game_state, name)) do
        {:ok, status, data, actions} -> {status, data, actions}
        # Nothing else would move the match forward
        {:error, _reason} -> finish(data, :aborted)
      end

    publish(status, data)
    if status != :playing, do: broadcast_lobby(status, data)
    {:next_state, status, data, actions}
  end

  def handle_event({:timeout, :idle}, :expired, _status, data) do
    announce_closed(data)
    {:stop, :normal}
  end

  @impl true
  def terminate(reason, _status, data) do
    unless reason in [:normal, :shutdown], do: announce_closed(data)
    :ok
  end

  defp await_return(data, player_id) do
    data = update_player(data, player_id, &%{&1 | presence: :disconnected})
    {data, {{:timeout, {:seat, player_id}}, data.disconnect_timeout_ms, :expired}}
  end

  defp give_up_seat(status, data, player_id) do
    {status, data, actions} = vacate_seat(status, data, player_id)
    player_gone(status, data, actions)
  end

  # Losing a player is not activity, so the idle timer only changes once nobody is left
  defp player_gone(status, data, actions) do
    publish(status, data)
    broadcast_lobby(status, data)
    idle = if humans(data) == [], do: [idle_timer(data)], else: []
    {:next_state, status, data, idle ++ actions}
  end

  # Seats

  # Reconnecting to an existing seat is allowed in every status
  defp take_seat(status, data, %{id: player_id, name: name} = player) do
    {_min, max_players} = Games.player_bounds(data.game_module)
    active = active_players(data)

    cond do
      seated?(data, player_id) ->
        {:ok, update_player(data, player_id, &%{&1 | name: rename(&1.name, name)})}

      length(active) >= max_players ->
        {:error, :room_full}

      status == :playing ->
        {:error, :game_in_progress}

      true ->
        number = length(active) + 1

        seat = %{
          id: player_id,
          name: rename("Player #{number}", name),
          role: default_role(number),
          presence: :connected,
          bot?: Map.get(player, :bot?, false),
          joined_at: DateTime.utc_now()
        }

        {:ok, %{data | players: active ++ [seat]}}
    end
  end

  defp vacate_seat(:waiting, data, player_id) do
    {:waiting, %{data | players: Enum.reject(data.players, &(&1.id == player_id))}, []}
  end

  defp vacate_seat(:finished, data, player_id) do
    {:finished, mark_left(data, player_id), []}
  end

  defp vacate_seat(:playing, data, player_id) do
    data = mark_left(data, player_id)
    remaining = active_players(data)

    if remaining != [] and Games.implements?(data.game_module, :handle_player_left, 2) do
      case advance_game(data, & &1.handle_player_left(data.game_state, player_id)) do
        {:ok, status, data, actions} -> {status, data, actions}
        {:error, _reason} -> finish(data, :aborted)
      end
    else
      case remaining do
        [winner] -> finish(data, {:winner, winner.id})
        _ -> finish(data, :aborted)
      end
    end
  end

  defp mark_left(data, player_id), do: update_player(data, player_id, &%{&1 | presence: :left})

  defp connect(data, player_id, connection) do
    data = if substituted?(data, player_id), do: dismiss_substitute(data, player_id), else: data
    data = update_player(data, player_id, &%{&1 | presence: :connected})

    if is_pid(connection) do
      put_in(data.connections[Process.monitor(connection)], player_id)
    else
      data
    end
  end

  # While a player is away, the bot is their only connection. It stops by itself once it
  # sees that the player is back
  defp dismiss_substitute(data, player_id) do
    {refs, connections} = Map.split_with(data.connections, fn {_ref, id} -> id == player_id end)
    for {ref, _id} <- refs, do: Process.demonitor(ref, [:flush])
    %{data | connections: connections}
  end

  defp active_players(data), do: Enum.reject(data.players, &(&1.presence == :left))
  defp seated?(data, player_id), do: Enum.any?(active_players(data), &(&1.id == player_id))
  defp enough_players?(data), do: valid_count?(data, length(active_players(data)))
  defp valid_count?(data, count), do: Games.valid_player_count?(data.game_module, count)

  # Players who are present or expected back, not counting any bots
  defp humans(data) do
    Enum.reject(active_players(data), &(&1.bot? or &1.presence == :substituted))
  end

  defp substituted?(data, player_id) do
    Enum.any?(data.players, &(&1.id == player_id and &1.presence == :substituted))
  end

  defp bot?(data, player_id), do: Enum.any?(data.players, &(&1.id == player_id and &1.bot?))

  defp check_bot_change(:playing, _data, _host_id), do: {:error, :game_in_progress}

  defp check_bot_change(_status, data, host_id) do
    if host_id(data) == host_id, do: :ok, else: {:error, :not_host}
  end

  defp check_bot_support(data) do
    if Games.supports_bots?(data.game_module), do: :ok, else: {:error, :bots_not_supported}
  end

  defp generate_bot_id,
    do: "bot_" <> Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)

  defp bot_name(data) do
    names = Enum.map(active_players(data), & &1.name)
    number = Enum.find(1..(length(names) + 1), &("Bot #{&1}" not in names))
    "Bot #{number}"
  end

  # The longest-seated human, so hosting passes on when the host leaves
  defp host_id(data) do
    case humans(data) do
      [host | _] -> host.id
      [] -> nil
    end
  end

  defp update_player(data, player_id, fun) do
    players = Enum.map(data.players, &if(&1.id == player_id, do: fun.(&1), else: &1))
    %{data | players: players}
  end

  defp rename(current, name) when is_binary(name) do
    case String.trim(name) do
      "" -> current
      trimmed -> trimmed
    end
  end

  defp rename(current, _name), do: current

  # Matches

  defp start_if_full(:waiting, data) do
    {_min, max_players} = Games.player_bounds(data.game_module)

    with true <- length(data.players) >= max_players,
         {:ok, data, actions} <- init_game(data) do
      {:playing, data, actions}
    else
      _ -> {:waiting, data, []}
    end
  end

  defp start_if_full(status, data), do: {status, data, []}

  defp begin_match(from, data) do
    case init_game(data) do
      {:ok, data, actions} -> commit(from, :playing, data, actions)
      {:error, reason} -> reply_error(from, reason)
    end
  end

  defp init_game(data) do
    players = active_players(data)

    guard_game(data, fn ->
      {game_state, effects} =
        case data.game_module.init_state(%{players: players}) do
          {:ok, game_state, effects} when is_list(effects) -> {game_state, effects}
          game_state -> {game_state, []}
        end

      data = %{
        data
        | players: assign_roles(players, game_state),
          game_state: game_state,
          game_result: :ongoing
      }

      {data, actions} = apply_effects(data, effects)
      {:ok, data, actions}
    end)
  end

  defp advance_game(data, fun) do
    guard_game(data, fn ->
      case fun.(data.game_module) do
        {:ok, game_state} -> settle(data, game_state, [])
        {:ok, game_state, effects} -> settle(data, game_state, effects)
        {:error, reason} -> {:error, reason}
      end
    end)
  end

  defp settle(data, game_state, effects) do
    data = %{data | game_state: game_state}

    {status, data, actions} =
      case data.game_module.check_status(game_state) do
        :ongoing ->
          {data, actions} = apply_effects(data, effects)
          {:playing, data, actions}

        result ->
          finish(data, validate_result!(result))
      end

    {:ok, status, data, actions}
  end

  defp validate_result!({:winner, player_id} = result) when is_binary(player_id), do: result
  defp validate_result!(:draw), do: :draw

  defp validate_result!({:finished, %{rankings: rankings}} = result) when is_list(rankings) do
    true = Enum.all?(rankings, &(is_list(&1) and &1 != []))
    result
  end

  defp finish(data, result) do
    cancels = for name <- Map.keys(data.timers), do: {{:timeout, {:game, name}}, :cancel}

    # Bots only stand in until the end of the match
    players =
      Enum.map(data.players, fn player ->
        if player.presence == :substituted, do: %{player | presence: :left}, else: player
      end)

    {:finished, %{data | players: players, game_result: result, timers: %{}}, cancels}
  end

  # Turns the effects requested by a game into state machine timers
  defp apply_effects(data, effects) do
    {actions, timers} =
      Enum.map_reduce(effects, data.timers, fn
        {:timer, name, ms}, timers when is_atom(name) and is_integer(ms) and ms > 0 ->
          expires_at = DateTime.add(DateTime.utc_now(), ms, :millisecond)
          {{{:timeout, {:game, name}}, ms, :expired}, Map.put(timers, name, expires_at)}

        {:cancel_timer, name}, timers when is_atom(name) ->
          {{{:timeout, {:game, name}}, :cancel}, Map.delete(timers, name)}
      end)

    {%{data | timers: timers}, actions}
  end

  defp guard_game(data, fun) do
    fun.()
  catch
    kind, reason ->
      Logger.error(
        "#{inspect(data.game_module)} failed in room #{data.room_id}: " <>
          Exception.format(kind, reason, __STACKTRACE__)
      )

      {:error, :game_error}
  end

  defp assign_roles(players, %{marks_by_player: marks_by_player})
       when is_map(marks_by_player) do
    Enum.map(players, &%{&1 | role: Map.get(marks_by_player, &1.id, &1.role)})
  end

  defp assign_roles(players, _game_state), do: players

  defp default_role(1), do: :player_1
  defp default_role(2), do: :player_2
  defp default_role(3), do: :player_3
  defp default_role(4), do: :player_4
  defp default_role(_), do: :player

  # Replies, timers, and broadcasts

  # Publishes a successful change, replies to the caller, and restarts the idle timer
  defp commit(from, status, data, actions, opts \\ []) do
    snapshot = publish(status, data)
    if Keyword.get(opts, :lobby?, true), do: broadcast_lobby(status, data)

    idle = if Keyword.get(opts, :activity?, true), do: [idle_timer(data)], else: []
    {:next_state, status, data, [{:reply, from, {:ok, snapshot}} | idle ++ actions]}
  end

  defp reply_error(from, reason) do
    {:keep_state_and_data, [{:reply, from, {:error, reason}}]}
  end

  # Setting a named timer replaces the previous one; :infinity cancels it
  defp idle_timer(data) do
    ms = if humans(data) == [], do: data.empty_timeout_ms, else: data.idle_timeout_ms
    {{:timeout, :idle}, ms, :expired}
  end

  defp default_empty_timeout(:infinity), do: :infinity
  defp default_empty_timeout(idle_timeout_ms), do: min(idle_timeout_ms, @default_empty_timeout_ms)

  defp to_snapshot(status, data) do
    {min_players, max_players} = Games.player_bounds(data.game_module)

    %{
      room_id: data.room_id,
      game_module: data.game_module,
      game_metadata: Games.metadata(data.game_module),
      players: data.players,
      host_id: host_id(data),
      can_start: status == :waiting and enough_players?(data),
      min_players: min_players,
      max_players: max_players,
      game_state: data.game_state,
      status: status,
      game_result: data.game_result,
      timers: data.timers,
      created_at: data.created_at
    }
  end

  # Every change of a room goes through here, before anybody hears of it
  defp publish(status, data) do
    save(status, data)
    snapshot = to_snapshot(status, data)
    RoomRegistry.put_snapshot(snapshot)
    broadcast_room(data, {:room_updated, snapshot})
    snapshot
  end

  defp save(status, data) do
    room =
      data
      |> Map.from_struct()
      |> Map.delete(:connections)
      |> Map.merge(%{status: status, connected: Map.values(data.connections)})

    Store.save(data.room_id, data.game_module, room)
  end

  defp announce_closed(data) do
    Store.delete(data.room_id)
    Registry.unregister(RoomRegistry, data.room_id)
    broadcast_room(data, {:room_closed, data.room_id})
    Phoenix.PubSub.broadcast(@pubsub, lobby_topic(), {:room_closed, data.room_id})
  end

  defp broadcast_room(data, message) do
    Phoenix.PubSub.broadcast(@pubsub, room_topic(data.room_id), message)
  end

  defp broadcast_lobby(status, data) do
    message = {:room_updated, to_snapshot(status, data)}
    Phoenix.PubSub.broadcast(@pubsub, lobby_topic(), message)
  end

  defp call(room_or_pid, request) do
    :gen_statem.call(via_or_pid(room_or_pid), request, @call_timeout_ms)
  end

  defp via_or_pid(pid) when is_pid(pid), do: pid
  defp via_or_pid(room_id) when is_binary(room_id), do: RoomRegistry.via_tuple(room_id)
end

defmodule Caissa.Room.Bot do
  @moduledoc """
  A process that plays one seat of a room, using the same API as a human player.

  It follows the room over PubSub, waits a moment when it can act, and picks one of the
  actions returned by the game's `bot_actions/2`. The game only gets the bot's own view of
  the state, so bots cannot see hidden information.

  A bot either owns its seat or, as a `:substitute`, plays for a disconnected player until
  they return (see `c:Caissa.Game.Behaviour.disconnect_policy/0`).

  The room starts bots and monitors them like any other connection. A bot stops when the
  room closes or its seat is gone or taken back. If it crashes, the seat is forfeited, so a
  broken bot cannot hang a match.
  """

  use GenServer, restart: :temporary

  alias Caissa.Games
  alias Caissa.Room.Manager

  @supervisor Caissa.Room.BotSupervisor
  @default_delay_ms 700
  @max_failures 3

  @type mode :: :owner | :substitute

  @doc """
  Starts a bot for the seat `player_id` of the calling room process.
  """
  @spec start(String.t(), String.t(), mode()) :: DynamicSupervisor.on_start_child()
  def start(room_id, player_id, mode) do
    opts = [room_id: room_id, room_pid: self(), player_id: player_id, mode: mode]
    DynamicSupervisor.start_child(@supervisor, {__MODULE__, opts})
  end

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  # Must not call the room, which is waiting for this to return
  @impl true
  def init(opts) do
    room_id = Keyword.fetch!(opts, :room_id)
    Process.monitor(Keyword.fetch!(opts, :room_pid))
    :ok = Manager.subscribe_room(room_id)

    {:ok,
     %{
       room_id: room_id,
       player_id: Keyword.fetch!(opts, :player_id),
       mode: Keyword.fetch!(opts, :mode),
       room: nil,
       pending?: false,
       failures: 0
     }}
  end

  @impl true
  def handle_info({:room_updated, room}, state) do
    if Enum.any?(room.players, &(&1.id == state.player_id and in_charge?(state.mode, &1))) do
      {:noreply, schedule(%{state | room: room})}
    else
      {:stop, :normal, state}
    end
  end

  def handle_info({:room_closed, _room_id}, state), do: {:stop, :normal, state}
  def handle_info({:DOWN, _ref, :process, _pid, _reason}, state), do: {:stop, :normal, state}

  def handle_info(:act, state) do
    state = %{state | pending?: false}

    # The room may have moved on while waiting
    if can_act?(state), do: act(state), else: {:noreply, state}
  end

  defp in_charge?(:owner, player), do: player.presence != :left
  defp in_charge?(:substitute, player), do: player.presence == :substituted

  defp act(%{room: room, player_id: player_id} = state) do
    view = Games.view(room, player_id).game_state
    action = Enum.random(room.game_module.bot_actions(view, player_id))

    opts = [substitute: state.mode == :substitute]

    case Manager.perform_action(state.room_id, player_id, action, opts) do
      {:ok, _room} ->
        {:noreply, %{state | failures: 0}}

      # Usually someone else acted first; repeated errors mean the game's bot is broken
      {:error, reason} when state.failures + 1 >= @max_failures ->
        {:stop, {:bot_action_failed, action, reason}, state}

      {:error, _reason} ->
        {:noreply, schedule(%{state | failures: state.failures + 1})}
    end
  end

  # A pending turn is kept, so frequent updates from others do not postpone it
  defp schedule(state) do
    if can_act?(state) and not state.pending? do
      Process.send_after(self(), :act, delay_ms())
      %{state | pending?: true}
    else
      state
    end
  end

  defp can_act?(state), do: state.player_id in Games.active_players(state.room)

  # Varies, so several bots do not act in lockstep
  defp delay_ms do
    base = Application.get_env(:caissa, :bot_delay_ms, @default_delay_ms)
    base + :rand.uniform(base + 1) - 1
  end
end

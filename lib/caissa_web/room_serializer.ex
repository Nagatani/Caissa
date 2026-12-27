defmodule CaissaWeb.RoomSerializer do
  @moduledoc """
  Converts internal Caissa room snapshots and game actions to/from JSON-compatible
  structures for external REST API and Phoenix Channel clients.
  """

  alias Caissa.Games

  @doc """
  Serializes a `Caissa.Room.Server` snapshot into a JSON-encodable map, as seen by `viewer`.

  Defaults to the public view, so hidden information is only sent when a player is named.
  """
  @spec serialize_room(map(), Caissa.Game.Behaviour.viewer()) :: map()
  def serialize_room(snapshot, viewer \\ :spectator) do
    snapshot = Games.view(snapshot, viewer)

    %{
      room_id: snapshot.room_id,
      game_id: snapshot.game_metadata.id,
      game_name: snapshot.game_metadata.name,
      game_description: snapshot.game_metadata.description,
      status: Atom.to_string(snapshot.status),
      min_players: snapshot.min_players,
      max_players: snapshot.max_players,
      host_id: snapshot.host_id,
      can_start: snapshot.can_start,
      players: Enum.map(snapshot.players, &serialize_player/1),
      game_result: serialize_result(snapshot.game_result),
      active_players: Games.active_players(snapshot),
      timers: Enum.map(snapshot.timers, &serialize_timer/1),
      game_state: serialize_game_state(snapshot.game_module, snapshot.game_state),
      created_at: DateTime.to_iso8601(snapshot.created_at)
    }
  end

  @doc """
  Serializes game metadata for the `/api/games` endpoint and lobby channel.
  """
  @spec serialize_game(module()) :: map()
  def serialize_game(game_module) do
    meta = Games.metadata(game_module)
    {min_players, max_players} = Games.player_bounds(game_module)

    %{
      id: meta.id,
      name: meta.name,
      description: meta.description,
      min_players: min_players,
      max_players: max_players,
      supports_bots: Games.supports_bots?(game_module)
    }
  end

  @doc """
  Parses an incoming JSON action payload for the given game module.
  """
  @spec parse_action(module(), map()) :: {:ok, term()} | {:error, atom() | String.t()}
  def parse_action(game_module, payload) when is_atom(game_module) and is_map(payload) do
    if Games.implements?(game_module, :parse_action, 1) do
      game_module.parse_action(payload)
    else
      {:ok, payload}
    end
  end

  def parse_action(_game_module, _payload), do: {:error, :invalid_action}

  @doc """
  Converts an error reason atom or string into a JSON-safe string.
  """
  @spec format_error(atom() | String.t()) :: String.t()
  def format_error(reason) when is_atom(reason), do: Atom.to_string(reason)
  def format_error(reason) when is_binary(reason), do: reason
  def format_error(reason), do: inspect(reason)

  # Private helpers

  defp serialize_player(player) do
    %{
      id: player.id,
      name: player.name,
      role: Atom.to_string(player.role),
      presence: Atom.to_string(player.presence),
      is_bot: player.bot?,
      joined_at: DateTime.to_iso8601(player.joined_at)
    }
  end

  defp serialize_result(nil), do: nil
  defp serialize_result(:ongoing), do: %{type: "ongoing"}
  defp serialize_result(:draw), do: %{type: "draw"}
  defp serialize_result(:aborted), do: %{type: "aborted"}
  defp serialize_result({:winner, winner_id}), do: %{type: "winner", winner_id: winner_id}

  defp serialize_result({:finished, %{rankings: rankings}}) do
    %{type: "ranking", rankings: rankings}
  end

  # `remaining_ms` lets clients count down without trusting their own clock
  defp serialize_timer({name, expires_at}) do
    %{
      name: Atom.to_string(name),
      expires_at: DateTime.to_iso8601(expires_at),
      remaining_ms: max(0, DateTime.diff(expires_at, DateTime.utc_now(), :millisecond))
    }
  end

  defp serialize_game_state(_game_module, nil), do: nil

  defp serialize_game_state(game_module, game_state) do
    if Games.implements?(game_module, :serialize_state, 1) do
      game_module.serialize_state(game_state)
    else
      game_state
    end
  end
end

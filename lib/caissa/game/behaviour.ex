defmodule Caissa.Game.Behaviour do
  @moduledoc """
  Behaviour for turn-based board game rules in Caissa.

  Any game module implementing this behaviour can be hosted inside a
  `Caissa.Room.Server` process without modifying the core room engine.
  """

  @type game_state :: term()
  @type player_id :: String.t()
  @type action :: term()
  @type status :: :ongoing | {:winner, player_id()} | :draw

  @doc """
  Initializes the game state from the given options map.

  When started by `Caissa.Room.Server`, `options` includes `:players`
  (a list of player maps or player IDs in join order).
  """
  @callback init_state(options :: map()) :: game_state()

  @doc """
  Returns the allowed number of players for the game (e.g., `2..2` or `[2, 4]`).
  """
  @callback valid_players_count() :: Range.t() | [pos_integer()]

  @doc """
  Validates and applies a player's action to the current game state.

  Returns `{:ok, new_state}` on a valid move, or `{:error, reason}` if invalid.
  """
  @callback handle_action(game_state(), player_id(), action()) ::
              {:ok, game_state()} | {:error, atom() | String.t()}

  @doc """
  Evaluates the current game state and returns `:ongoing`, `{:winner, player_id}`, or `:draw`.
  """
  @callback check_status(game_state()) :: status()

  @doc """
  Optional metadata describing the game for lobby display and selection.
  """
  @callback metadata() :: %{
              id: String.t(),
              name: String.t(),
              description: String.t()
            }

  @doc """
  Optional callback to convert internal game state into a JSON-encodable map
  for external APIs and WebSocket channels.
  """
  @callback serialize_state(game_state()) :: map()

  @doc """
  Optional callback to parse a JSON-decoded action payload (string-keyed map)
  from external clients into an internal game action term.
  """
  @callback parse_action(payload :: map()) :: {:ok, action()} | {:error, atom() | String.t()}

  @doc """
  Optional callback invoked when a player leaves during a match, or does not reconnect
  in time. At least one other player is still seated.

  Return the state in which the remaining players carry on (e.g. skip the player's
  turns). `check_status/1` runs afterwards, so the game can also end here.

  Without this callback the match ends: the last remaining player wins, or the result is
  `:aborted` when two or more remain.
  """
  @callback handle_player_left(game_state(), player_id()) :: {:ok, game_state()}

  @optional_callbacks [metadata: 0, serialize_state: 1, parse_action: 1, handle_player_left: 2]
end

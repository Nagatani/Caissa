defmodule Caissa.Game.Behaviour do
  @moduledoc """
  Behaviour for multiplayer board game rules in Caissa, turn-based or simultaneous.

  Any game module implementing this behaviour can be hosted inside a
  `Caissa.Room.Server` process without modifying the core room engine.

  Callbacks are pure functions. Anything that needs a process, such as a time limit, is
  requested by returning effects next to the new state:

      {:ok, state, [{:timer, :turn, 30_000}]}

  ## Effects

    * `{:timer, name, ms}` - calls `handle_timeout/2` with `name` after `ms`. Starting a
      timer with the same name replaces the previous one
    * `{:cancel_timer, name}` - cancels a timer

  All timers are cancelled when the match ends.
  """

  @type game_state :: term()
  @type player_id :: String.t()
  @type action :: term()
  @type timer_name :: atom()
  @type effect :: {:timer, timer_name(), pos_integer()} | {:cancel_timer, timer_name()}
  @type transition :: {:ok, game_state()} | {:ok, game_state(), [effect()]}

  @typedoc """
  `rankings` lists groups of player IDs from first to last place. Players in the same
  group are tied, which also covers team wins: `[["a", "c"], ["b", "d"]]`.
  """
  @type status ::
          :ongoing
          | {:winner, player_id()}
          | :draw
          | {:finished, %{rankings: [[player_id()]]}}

  @typedoc "The player a state is shown to, or `:spectator` for everyone else."
  @type viewer :: player_id() | :spectator

  @doc """
  Initializes the game state from the given options map.

  When started by `Caissa.Room.Server`, `options` includes `:players`
  (a list of player maps or player IDs in join order).

  Return `{:ok, state, effects}` to start timers together with the match.
  """
  @callback init_state(options :: map()) :: game_state() | {:ok, game_state(), [effect()]}

  @doc """
  Returns the allowed number of players for the game (e.g., `2..2` or `[2, 4]`).
  """
  @callback valid_players_count() :: Range.t() | [pos_integer()]

  @doc """
  Validates and applies a player's action to the current game state.

  Returns `{:ok, new_state}` or `{:ok, new_state, effects}` on a valid move, or
  `{:error, reason}` if invalid. Any seated player can act at any time, so turn-based
  games check the turn here. Actions are applied one at a time, in arrival order.
  """
  @callback handle_action(game_state(), player_id(), action()) ::
              transition() | {:error, atom() | String.t()}

  @doc """
  Evaluates the current game state.

  Returns `:ongoing`, `{:winner, player_id}`, `:draw`, or
  `{:finished, %{rankings: [[player_id]]}}` for games with more than two outcomes.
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
  @callback handle_player_left(game_state(), player_id()) :: transition()

  @doc """
  Optional callback invoked when a timer requested with a `:timer` effect expires.
  Required for games that use timers.
  """
  @callback handle_timeout(game_state(), timer_name()) :: transition()

  @doc """
  Optional callback returning the players who can currently act, for display.

  Without it, the state's `:current_turn` is used. Simultaneous games return everyone
  who has not submitted yet.
  """
  @callback active_players(game_state()) :: [player_id()]

  @doc """
  Optional callback hiding secret information from a viewer, such as other hands or
  choices that are not revealed yet.

  Returns a state of the same shape, which is then rendered or passed to
  `serialize_state/1`. Without it, everyone sees the full state.
  """
  @callback view_state(game_state(), viewer()) :: game_state()

  @doc """
  Optional callback listing actions a bot may choose from. Bots can only be added to games
  that implement it.

  It is called when `player_id` can act, with the state as seen by that player (see
  `view_state/2`), and must return at least one valid action. A bot picks one at random,
  so return only the good ones to make it stronger.
  """
  @callback bot_actions(game_state(), player_id()) :: [action(), ...]

  @doc """
  Optional callback choosing what happens when a player disconnects during a match and does
  not come back in time.

    * `:forfeit` (default) - the player is out, see `handle_player_left/2`
    * `:bot` - a bot plays for them until they return or the match ends. Requires
      `bot_actions/2`

  Leaving on purpose always forfeits.
  """
  @callback disconnect_policy() :: :forfeit | :bot

  @optional_callbacks metadata: 0,
                      disconnect_policy: 0,
                      bot_actions: 2,
                      serialize_state: 1,
                      parse_action: 1,
                      handle_player_left: 2,
                      handle_timeout: 2,
                      active_players: 1,
                      view_state: 2
end

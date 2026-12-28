defmodule Caissa.Games do
  @moduledoc """
  The games people can play. Without configuration these are the bundled games. To choose
  them, and to add your own, list them in `config/config.exs` in display order. The first one
  is the default:

      config :caissa, :games, [MyGames.TreasureHunt, Caissa.Games.Chess]

  Provides safe lookup from string identifiers to game modules without
  converting untrusted input to atoms.
  """

  @bundled [
    Caissa.Games.TicTacToe,
    Caissa.Games.Reversi,
    Caissa.Games.Chess,
    Caissa.Games.ConnectFour,
    Caissa.Games.ColorReversi,
    Caissa.Games.NumberPick
  ]

  @doc """
  Returns the games that come with Caissa.
  """
  @spec bundled() :: [module()]
  def bundled, do: @bundled

  @doc """
  Returns all registered game modules.
  """
  @spec list_games() :: [module()]
  def list_games, do: Application.get_env(:caissa, :games, @bundled)

  @doc """
  Raises when the configured games cannot be used, so mistakes show up at startup with a
  clear message instead of in the middle of a match.
  """
  @spec validate!() :: :ok
  def validate! do
    if list_games() == [], do: raise(ArgumentError, "config :caissa, :games must list a game")

    for mod <- list_games(),
        {function, arity} <- [
          init_state: 1,
          valid_players_count: 0,
          handle_action: 3,
          check_status: 1
        ],
        not implements?(mod, function, arity) do
      raise ArgumentError,
            "#{inspect(mod)} is listed in config :caissa, :games, but does not define " <>
              "#{function}/#{arity}. Check the module name and Caissa.Game.Behaviour"
    end

    ids = Enum.map(list_games(), &metadata(&1).id)

    case ids -- Enum.uniq(ids) do
      [] ->
        :ok

      [id | _] ->
        raise ArgumentError, "more than one game in config :caissa, :games has the ID #{id}"
    end
  end

  @doc """
  Returns metadata maps for all registered games.
  """
  @spec list_game_metadata() :: [map()]
  def list_game_metadata do
    Enum.map(list_games(), &metadata/1)
  end

  @doc """
  Returns the default game module.
  """
  @spec default_game() :: module()
  def default_game, do: hd(list_games())

  @doc """
  Resolves a game string ID (e.g., `"tic_tac_toe"`) to its module.
  """
  @spec fetch_module(String.t()) :: {:ok, module()} | {:error, :unknown_game}
  def fetch_module(game_id) when is_binary(game_id) do
    case Enum.find(list_games(), fn mod -> metadata(mod).id == game_id end) do
      nil -> {:error, :unknown_game}
      mod -> {:ok, mod}
    end
  end

  def fetch_module(_), do: {:error, :unknown_game}

  @doc """
  Returns metadata for a given game module.
  """
  @spec metadata(module()) :: map()
  def metadata(mod) when is_atom(mod) do
    if implements?(mod, :metadata, 0) do
      mod.metadata()
    else
      name = mod |> Module.split() |> List.last()

      %{
        id: Macro.underscore(name),
        name: name,
        description: ""
      }
    end
  end

  @doc """
  Checks whether a game module defines an optional callback.

  Loads the module first: `function_exported?/3` alone returns `false` for modules that
  have not been used yet, which is common in development.
  """
  @spec implements?(module(), atom(), arity()) :: boolean()
  def implements?(mod, function, arity) do
    Code.ensure_loaded?(mod) and function_exported?(mod, function, arity)
  end

  @doc """
  Returns the IDs of the players who can act now, or `[]` when no match is running.
  """
  @spec active_players(map()) :: [String.t()]
  def active_players(%{status: :playing, game_module: mod, game_state: state}) do
    if implements?(mod, :active_players, 1) do
      mod.active_players(state)
    else
      case state do
        %{current_turn: player_id} when is_binary(player_id) -> [player_id]
        _ -> []
      end
    end
  end

  def active_players(_snapshot), do: []

  @doc """
  Returns whether bots can play the game.
  """
  @spec supports_bots?(module()) :: boolean()
  def supports_bots?(mod), do: implements?(mod, :bot_actions, 2)

  @doc """
  Returns what happens to players who disconnect during a match and do not return in time.
  """
  @spec disconnect_policy(module()) :: :forfeit | :bot
  def disconnect_policy(mod) do
    if supports_bots?(mod) and implements?(mod, :disconnect_policy, 0),
      do: mod.disconnect_policy(),
      else: :forfeit
  end

  @doc """
  Restricts a room snapshot to what `viewer` may see.

  Snapshots from `Caissa.Room.Manager` and PubSub contain the full game state. Apply this
  before anything leaves the server.
  """
  @spec view(map(), Caissa.Game.Behaviour.viewer()) :: map()
  def view(%{game_state: nil} = snapshot, _viewer), do: snapshot

  def view(%{game_module: mod, game_state: state} = snapshot, viewer) do
    if implements?(mod, :view_state, 2) do
      %{snapshot | game_state: mod.view_state(state, viewer)}
    else
      snapshot
    end
  end

  @doc """
  Checks whether a given player count is valid for the game module.
  """
  @spec valid_player_count?(module(), non_neg_integer()) :: boolean()
  def valid_player_count?(mod, count) when is_atom(mod) and is_integer(count) do
    count in mod.valid_players_count()
  end

  @doc """
  Returns the minimum and maximum player counts for a game module.
  """
  @spec player_bounds(module()) :: {pos_integer(), pos_integer()}
  def player_bounds(mod) when is_atom(mod) do
    counts = mod.valid_players_count()

    case counts do
      %Range{first: first, last: last} -> {first, last}
      list when is_list(list) -> {Enum.min(list), Enum.max(list)}
    end
  end
end

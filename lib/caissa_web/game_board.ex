defmodule CaissaWeb.GameBoard do
  @moduledoc """
  Behaviour for the LiveView board of a game.

  The board of `MyGames.TreasureHunt` is the module `MyGames.TreasureHunt.Board`. It is
  found by that name, so there is nothing to register:

      defmodule MyGames.TreasureHunt.Board do
        use CaissaWeb.GameBoard

        @impl true
        def board(assigns) do
          ~H\"""
          <button phx-click={act(%{type: "dig"})} disabled={!@can_act?}>掘る</button>
          \"""
        end
      end

  Write its CSS in a file next to the board, with the same name: `board.css` for `board.ex`.
  It is loaded by itself and only applies to the elements of this board, so short class
  names are fine. `lib/caissa_web/stylesheet.css` lists the colours and classes to build on.

  A game without a board can still be played by external clients.

  `CaissaWeb.RoomLive` shows everything games have in common: whose turn it is, time
  limits, results, players, and the start, leave and rematch buttons.
  """

  alias Phoenix.LiveView.JS

  @doc """
  Renders the board. Only called once a match has started, with these assigns:

    * `@game` - the game state, as this viewer may see it (see `view_state/2`)
    * `@can_act?` - whether this viewer can act now. Always false for spectators
    * `@player_id` - the viewer's player ID
    * `@room` - the room, including `@room.players` and `@room.status`
    * `@ui` - what this viewer last passed to `set_ui/1`, with string keys
  """
  @callback board(assigns :: map()) :: Phoenix.LiveView.Rendered.t()

  @doc """
  Optional symbol, CSS class and label of each seat, in join order. Use symbols that
  differ, so players can be told apart without relying on colour alone.

  The class is one of `caissa-red`, `caissa-blue`, `caissa-green`, `caissa-yellow`,
  `caissa-black` and `caissa-white`, or your own from `board.css`.
  """
  @callback seats() :: [{symbol :: String.t(), class :: String.t(), label :: String.t()}]

  @doc """
  Optional messages for the error reasons returned by the game.
  """
  @callback error_messages() :: %{atom() => String.t()}

  @optional_callbacks seats: 0, error_messages: 0

  defmacro __using__(_opts) do
    quote do
      use CaissaWeb, :html
      import CaissaWeb.GameBoard, only: [act: 1, set_ui: 1, player_name: 2]
      @behaviour CaissaWeb.GameBoard

      # Also noticed when the file is created later
      @external_resource Path.rootname(__ENV__.file) <> ".css"
      @caissa_css CaissaWeb.GameBoard.__read_css__(Path.rootname(__ENV__.file) <> ".css")
      @doc false
      def __css__, do: @caissa_css
    end
  end

  @doc false
  def __read_css__(path) do
    case File.read(path) do
      {:ok, css} -> css
      {:error, _reason} -> nil
    end
  end

  @doc """
  Sends an action to the game when used as a `phx-click`.

  The payload is the JSON an external client would send, and goes through the game's
  `parse_action/1`.
  """
  @spec act(map()) :: JS.t()
  def act(payload), do: JS.push("game_action", value: payload)

  @doc """
  Remembers something for this viewer only, such as a selected piece, when used as a
  `phx-click`. Replaces the previous value.

  The board gets it back as `@ui` with string keys: `set_ui(%{selected: 3})` becomes
  `@ui["selected"]`. It is reset after an action and while the viewer cannot act. Like all
  input, it comes from the browser, so do not trust it.
  """
  @spec set_ui(map()) :: JS.t()
  def set_ui(values), do: JS.push("board_ui", value: values)

  @doc "Returns the name of a player in the room."
  @spec player_name(map(), String.t()) :: String.t()
  def player_name(room, player_id) do
    Enum.find_value(room.players, "プレイヤー", &(&1.id == player_id && &1.name))
  end
end

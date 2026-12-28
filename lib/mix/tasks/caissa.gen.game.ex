defmodule Mix.Tasks.Caissa.Gen.Game do
  @shortdoc "Generates a new game with a board and a test"

  @moduledoc """
  Generates a new game that can be played right away, as a starting point for your own.

      $ mix caissa.gen.game treasure_hunt --players 2..4

  This creates:

    * `lib/my_games/treasure_hunt/game.ex` - the rules
    * `lib/my_games/treasure_hunt/board.ex` - the board shown in the browser
    * `lib/my_games/treasure_hunt/board.css` - the styles of the board
    * `test/my_games/treasure_hunt_test.exs` - a test playing random matches

  and adds `MyGames.TreasureHunt` to the games in `config/config.exs`. The example is turn-based with a
  time limit, bots and rankings, so replace its rules with your own. See `docs/tutorial.md`.

  ## Options

    * `--players` - number of players, such as `2` or `2..4` (default: `2..4`)
  """

  use Mix.Task

  @impl true
  def run(args) do
    {opts, positional} = OptionParser.parse!(args, strict: [players: :string])

    id =
      case positional do
        [id] -> id
        _ -> Mix.raise("Expected one game ID, for example: mix caissa.gen.game treasure_hunt")
      end

    unless id =~ ~r/\A[a-z][a-z0-9]*(_[a-z0-9]+)*\z/ do
      Mix.raise("The game ID must be in snake_case, for example: treasure_hunt")
    end

    {min, max} = parse_players(Keyword.get(opts, :players, "2..4"))
    name = Macro.camelize(id)

    bindings = [
      id: id,
      module: "MyGames.#{name}",
      title: id |> String.split("_") |> Enum.map_join(" ", &String.capitalize/1),
      min: min,
      max: max
    ]

    create("lib/my_games/#{id}/game.ex", game_template(), bindings)
    create("lib/my_games/#{id}/board.ex", board_template(), bindings)
    Mix.Generator.create_file("lib/my_games/#{id}/board.css", board_css())
    create("test/my_games/#{id}_test.exs", test_template(), bindings)
    register("MyGames.#{name}")

    Mix.shell().info("""

    Your game is ready. (Re)start the server and pick it in the lobby:

        mix phx.server

    Then change the rules in lib/my_games/#{id}/game.ex and the board in
    lib/my_games/#{id}/board.ex and board.css. See docs/tutorial.md for a walkthrough.
    """)
  end

  @games_file "config/config.exs"
  @marker "\n  # mix caissa.gen.game adds new games here"

  @doc false
  def marker, do: @marker

  defp register(module) do
    config = if File.exists?(@games_file), do: File.read!(@games_file), else: ""

    cond do
      config =~ ~r/^\s*#{Regex.escape(module)},?$/m ->
        :ok

      String.contains?(config, @marker) ->
        updated = String.replace(config, @marker, ",\n  #{module}#{@marker}", global: false)
        File.write!(@games_file, updated)
        Mix.shell().info([:green, "* updating ", :reset, @games_file])

      true ->
        Mix.shell().info("""

        Add your game to #{@games_file}, before import_config, to make it available:

            config :caissa, :games, [#{module}]
        """)
    end
  end

  defp parse_players(value) do
    bounds =
      case String.split(value, "..") do
        [count] -> [count, count]
        bounds -> bounds
      end

    with [min, max] <- Enum.map(bounds, &Integer.parse/1),
         {min, ""} when min >= 1 <- min,
         {max, ""} when max >= min <- max do
      {min, max}
    else
      _ -> Mix.raise("Invalid --players #{inspect(value)}. Use a number or a range, like 2..4")
    end
  end

  defp create(path, template, bindings) do
    content = template |> EEx.eval_string(bindings) |> Code.format_string!()
    Mix.Generator.create_file(path, [content, "\n"])
  end

  defp game_template do
    ~S'''
    defmodule <%= module %> do
      @moduledoc """
      TODO: describe the rules.

      Example rules: players take turns adding 1 to 3 points, and the match ends after
      five rounds. The highest total wins.
      """

      @behaviour Caissa.Game.Behaviour

      alias Caissa.Game.Helpers

      @rounds 5
      @turn_ms :timer.seconds(60)

      @impl true
      def metadata do
        %{id: "<%= id %>", name: "<%= title %>", description: "TODO: describe the game"}
      end

      @impl true
      def valid_players_count, do: <%= min %>..<%= max %>

      @impl true
      def init_state(options) do
        order = Helpers.player_ids(options)

        state = %{
          order: order,
          current_turn: hd(order),
          turns_left: Map.new(order, &{&1, @rounds}),
          scores: Map.new(order, &{&1, 0}),
          left: []
        }

        {:ok, state, turn_timer()}
      end

      @impl true
      def handle_action(%{current_turn: turn}, player_id, _action) when turn != player_id do
        {:error, :not_your_turn}
      end

      def handle_action(state, player_id, {:add, points}) when points in 1..3 do
        {:ok, end_turn(update_in(state.scores[player_id], &(&1 + points))), turn_timer()}
      end

      def handle_action(_state, _player_id, _action), do: {:error, :invalid_action}

      @impl true
      def handle_timeout(state, :turn), do: {:ok, end_turn(state), turn_timer()}

      @impl true
      def handle_player_left(state, player_id) do
        next =
          if state.current_turn == player_id,
            do: Helpers.next_player(state.order, player_id),
            else: state.current_turn

        state = %{
          state
          | order: List.delete(state.order, player_id),
            current_turn: next,
            left: [player_id | state.left]
        }

        {:ok, state, turn_timer()}
      end

      @impl true
      def check_status(state) do
        if length(state.order) < <%= min(min, 2) %> or Enum.all?(state.order, &(state.turns_left[&1] == 0)) do
          Helpers.rank_by_score(state.order, state.scores, state.left)
        else
          :ongoing
        end
      end

      # :bot lets a bot play for players who disconnect; :forfeit removes them
      @impl true
      def disconnect_policy, do: :bot

      @impl true
      def bot_actions(_state, _player_id), do: Enum.map(1..3, &{:add, &1})

      @impl true
      def serialize_state(state), do: Map.take(state, [:order, :current_turn, :turns_left, :scores])

      @impl true
      def parse_action(%{"type" => "add", "points" => points}) when is_integer(points) do
        {:ok, {:add, points}}
      end

      def parse_action(_payload), do: {:error, :invalid_action}

      defp end_turn(%{current_turn: player_id} = state) do
        state = update_in(state.turns_left[player_id], &(&1 - 1))
        %{state | current_turn: Helpers.next_player(state.order, player_id)}
      end

      defp turn_timer, do: [{:timer, :turn, @turn_ms}]
    end
    '''
  end

  defp board_template do
    ~S'''
    defmodule <%= module %>.Board do
      @moduledoc false

      use CaissaWeb.GameBoard

      # Available here: @game, @can_act?, @player_id, @room and @ui. See CaissaWeb.GameBoard
      @impl true
      def board(assigns) do
        ~H"""
        <div id="<%= String.replace(id, "_", "-") %>-board" class="layout">
          <ul class="scores">
            <li :for={{player_id, score} <- @game.scores}>
              {player_name(@room, player_id)} <strong>{score}</strong>
            </li>
          </ul>

          <div class="choices">
            <button
              :for={points <- 1..3}
              id={"add-#{points}"}
              type="button"
              phx-click={act(%{type: "add", points: points})}
              disabled={!@can_act?}
              class="caissa-button caissa-primary"
            >
              +{points}
            </button>
          </div>
        </div>
        """
      end
    end
    '''
  end

  defp board_css do
    """
    /* Only applies to this board. The colours follow the light and dark theme */
    .layout {
      display: grid;
      gap: 1.5rem;
      inline-size: min(100%, 24rem);
    }

    .scores li {
      display: flex;
      justify-content: space-between;
      padding-block: 0.5rem;
      border-block-end: 1px solid var(--caissa-border);
    }

    .choices {
      display: flex;
      justify-content: center;
      gap: 0.75rem;

      & button {
        inline-size: 3.5rem;
        aspect-ratio: 1;
        font-size: 1.125rem;
      }
    }
    """
  end

  defp test_template do
    ~S'''
    defmodule <%= module %>Test do
      use ExUnit.Case, async: true

      alias <%= module %>, as: Game

      # Plays random matches, including timeouts and players leaving, to find rules that
      # crash, get stuck or cannot be shown to clients
      test "random matches are well behaved" do
        Caissa.GameConformance.check(Game)
      end

      test "reads actions sent by the board" do
        assert {:ok, {:add, 2}} = Game.parse_action(%{"type" => "add", "points" => 2})
        assert {:error, _reason} = Game.parse_action(%{"type" => "unknown"})
      end
    end
    '''
  end
end

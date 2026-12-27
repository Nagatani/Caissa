defmodule Mix.Tasks.Caissa.Gen.Game do
  @shortdoc "Generates a new game module and its test"

  @moduledoc """
  Generates a playable game module and a test, as a starting point for a new game.

      $ mix caissa.gen.game treasure_hunt --players 2..4

  This creates `lib/caissa/games/treasure_hunt.ex` and
  `test/caissa/games/treasure_hunt_test.exs`. The generated game is turn-based with a time
  limit, leavers and rankings, so replace the example rules with your own.

  ## Options

    * `--players` - number of players, such as `2`, `2..4` (default: `2..4`)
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
      module: "Caissa.Games.#{name}",
      alias: name,
      title: id |> String.split("_") |> Enum.map_join(" ", &String.capitalize/1),
      min: min,
      max: max
    ]

    create("lib/caissa/games/#{id}.ex", game_template(), bindings)
    create("test/caissa/games/#{id}_test.exs", test_template(), bindings)

    Mix.shell().info("""

    Next steps:

      1. Replace the example rules in lib/caissa/games/#{id}.ex
      2. Add Caissa.Games.#{name} to @games in lib/caissa/games.ex
      3. Add it to test/caissa/games/conformance_test.exs
      4. Add a board to lib/caissa_web/components/game_boards.ex

    See docs/adding_a_game.md for details.
    """)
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

  defp test_template do
    ~S'''
    defmodule <%= module %>Test do
      use ExUnit.Case, async: true

      alias <%= module %>

      # Plays random matches, including timeouts and players leaving
      test "random matches are well behaved" do
        Caissa.GameConformance.check(<%= alias %>, fn _state, _player_id ->
          %{"type" => "add", "points" => Enum.random(1..3)}
        end)
      end
    end
    '''
  end
end

defmodule Caissa.Docs.TutorialTest do
  # Runs the code printed in docs/tutorial.md, so the tutorial cannot go stale
  use CaissaWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Caissa.Room.Manager

  # Renamed, so readers can create the real game in their own copy
  defp code(file) do
    [_, block] = Regex.run(~r/```elixir\n# #{Regex.escape(file)}\n(.*?)```/s, tutorial())
    block
  end

  defp tutorial, do: File.read!("docs/tutorial.md")

  defp compile(file) do
    source = file |> code() |> String.replace("MyGames.", "TutorialGames.")
    [{module, _binary}] = Code.compile_string(source, file)
    module
  end

  test "the finished game works in the browser and passes its tests", %{conn: conn} do
    game = compile("lib/my_games/treasure_hunt/game.ex")
    _board = compile("lib/my_games/treasure_hunt/board.ex")

    # The tutorial's own tests
    tests = compile("test/my_games/treasure_hunt_test.exs")
    for test <- tests.__ex_unit__().tests, do: apply(tests, test.name, [%{}])

    {:ok, room_id} = Manager.create_room(game_module: game)
    on_exit(fn -> Manager.close_room(room_id) end)
    {:ok, view, _html} = live(conn, ~p"/rooms/#{room_id}?name=First")
    {:ok, second, _html} = live(conn, ~p"/rooms/#{room_id}?name=Second")
    view |> element("#start-game-btn") |> render_click()

    {:ok, %{game_state: %{treasures: treasures}}} = Manager.get_room_state(room_id)
    view |> element("#cell-#{hd(treasures)}") |> render_click()

    assert has_element?(second, "#cell-#{hd(treasures)}", "★")
    assert has_element?(second, "#treasure-hunt-remaining", "4")
    assert has_element?(view, "#turn-message", "あなたの番です")
  end

  test "code is formatted" do
    for [_, block] <- Regex.scan(~r/```elixir\n(.*?)```/s, tutorial()) do
      assert block == IO.iodata_to_binary([format(block), "\n"])
    end
  end

  defp format(source) do
    Code.format_string!(source, plugins: [Phoenix.LiveView.HTMLFormatter], sigils: [])
  end

  test "the CSS has the classes of the board" do
    [_, css] = Regex.run(~r/```css\n(.*?)```/s, tutorial())
    board = code("lib/my_games/treasure_hunt/board.ex")

    for [_, class] <- Regex.scan(~r/class="(\w+)"/, board) ++ [[nil, "cell"], [nil, "treasure"]] do
      assert css =~ ".#{class} "
    end
  end

  test "the documents install the current version" do
    version = Mix.Project.config()[:version]

    for file <- ["README.md", "docs/tutorial.md", "docs/installation.md"] do
      assert File.read!(file) =~ ~s({:caissa, github: "Nagatani/Caissa", tag: "v#{version}"})
    end
  end

  test "links to files in the repository exist" do
    for [_, path] <- Regex.scan(~r/\]\((?!http)([^)]+)\)/, tutorial()) do
      assert File.exists?(path |> String.replace(~r/#.*/, "") |> Path.expand("docs")),
             "#{path} does not exist"
    end
  end
end

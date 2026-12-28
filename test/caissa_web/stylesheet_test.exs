defmodule CaissaWeb.StylesheetTest do
  use CaissaWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Caissa.Games
  alias Caissa.Room.Manager

  # Returns the addresses of the stylesheets on the page
  defp stylesheets(html) do
    html |> LazyHTML.from_document() |> LazyHTML.query("link") |> LazyHTML.attribute("href")
  end

  test "pages load the shared styles, and rooms those of their game", %{conn: conn} do
    {:ok, _lobby, html} = live(conn, ~p"/nested/games")
    assert ["/nested/games/caissa-css/caissa.css?v=" <> _] = stylesheets(html)

    for game <- Games.bundled() do
      id = Games.metadata(game).id
      {:ok, room_id} = Manager.create_room(game_module: game)
      on_exit(fn -> Manager.close_room(room_id) end)

      {:ok, _room, html} = live(conn, "/rooms/#{room_id}")
      assert [shared, board] = stylesheets(html)
      assert board =~ "/caissa-css/games/#{id}.css?v="

      for href <- [shared, board] do
        conn = get(conn, href)
        assert response_content_type(conn, :css) =~ "utf-8"
        assert ["public, max-age=" <> _] = get_resp_header(conn, "cache-control")
      end

      assert conn |> get(board) |> response(200) =~ ~s([data-caissa-game="#{id}"])
    end
  end

  test "animations of a board are moved out of its scope", %{conn: conn} do
    defmodule Animated do
      def metadata, do: %{id: "animated", name: "Animated", description: ""}
    end

    defmodule Animated.Board do
      def __css__ do
        ".cell { color: red } @keyframes animated-in { from { scale: 0 } } .b { color: blue }"
      end
    end

    games = Application.get_env(:caissa, :games)
    Application.put_env(:caissa, :games, [Animated])

    on_exit(fn ->
      if games,
        do: Application.put_env(:caissa, :games, games),
        else: Application.delete_env(:caissa, :games)
    end)

    css = conn |> get("/caissa-css/games/animated.css") |> response(200)
    assert [animation, rules] = String.split(css, ":where")
    assert animation =~ "@keyframes animated-in { from { scale: 0 } }"
    assert rules =~ ~r/\.cell \{ color: red \}\s+\.b \{ color: blue \}/
  end

  test "an outdated address is not cached", %{conn: conn} do
    conn = get(conn, "/caissa-css/caissa.css?v=old")
    assert response(conn, 200) =~ "--caissa-accent"
    assert get_resp_header(conn, "cache-control") == ["no-cache"]
  end

  test "other files are not served", %{conn: conn} do
    for path <- ["games/unknown.css", "../mix.exs", "stylesheet.ex"] do
      assert conn |> get("/caissa-css/" <> path) |> response(404)
    end
  end
end

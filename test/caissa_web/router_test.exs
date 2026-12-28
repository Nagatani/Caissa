defmodule CaissaWeb.RouterTest do
  use CaissaWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Caissa.Room.Manager

  test "links stay below the path Caissa is mounted at", %{conn: conn} do
    {:ok, lobby, _html} = live(conn, ~p"/nested/games")
    assert has_element?(lobby, "header a[href='/nested/games']", "Arcade")

    assert {:error, {:live_redirect, %{to: room_path}}} =
             lobby
             |> form("#create-room-form", lobby: %{player_name: "A&B", game_id: "chess"})
             |> render_submit()

    assert "/nested/games/rooms/" <> rest = room_path
    [room_id, "name=A%26B"] = String.split(rest, "?")
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, room, _html} = live(conn, room_path)
    assert has_element?(room, "#player-slot-1", "A&B")
    assert has_element?(room, "#back-to-lobby-link[href='/nested/games']")

    room |> element("#leave-room-btn") |> render_click()
    assert_redirect(room, "/nested/games")
  end

  test "on_mount hooks of the app run", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/login"}}} = live(conn, ~p"/nested/games?banned=1")
  end

  test "a layout of the app replaces the header", %{conn: conn} do
    {:ok, lobby, _html} = live(conn, ~p"/nested/plain")
    assert has_element?(lobby, "#own-layout #create-room-form")
    refute has_element?(lobby, "header")
    refute has_element?(lobby, "#flash-group")
  end
end

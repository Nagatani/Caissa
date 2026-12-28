defmodule CaissaServer.RouterTest do
  use CaissaServer.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "serves the lobby, rooms and API of Caissa", %{conn: conn} do
    {:ok, lobby, html} = live(conn, "/")
    assert has_element?(lobby, "#create-room-form")
    assert html =~ "/assets/js/app.js"

    assert %{"games" => [_ | _]} = conn |> get("/api/games") |> json_response(200)
    assert %{"room_id" => room_id} = conn |> post("/api/rooms", %{}) |> json_response(201)
    on_exit(fn -> Caissa.Room.Manager.close_room(room_id) end)

    {:ok, room, _html} = live(conn, "/rooms/#{room_id}")
    assert has_element?(room, "#player-slot-1")
  end
end

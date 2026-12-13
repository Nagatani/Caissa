defmodule CaissaWeb.Api.RoomControllerTest do
  use CaissaWeb.ConnCase, async: false

  alias Caissa.Room.Manager

  test "GET /api/games lists registered games with CORS headers", %{conn: conn} do
    conn = get(conn, ~p"/api/games")

    assert ["*"] = get_resp_header(conn, "access-control-allow-origin")
    assert %{"games" => [game | _]} = json_response(conn, 200)
    assert game["id"] == "tic_tac_toe"
    assert game["min_players"] == 2
    assert game["max_players"] == 2
  end

  test "OPTIONS /api/rooms responds with 204 preflight headers", %{conn: conn} do
    conn = options(conn, "/api/rooms")

    assert conn.status == 204
    assert ["*"] = get_resp_header(conn, "access-control-allow-origin")
    assert [methods] = get_resp_header(conn, "access-control-allow-methods")
    assert methods =~ "POST"
  end

  test "POST /api/rooms creates a room and GET /api/rooms/:id returns JSON snapshot", %{
    conn: conn
  } do
    conn = post(conn, ~p"/api/rooms", %{game_id: "tic_tac_toe"})
    assert %{"room_id" => room_id, "room" => room} = json_response(conn, 201)
    on_exit(fn -> Manager.close_room(room_id) end)

    assert room["room_id"] == room_id
    assert room["game_id"] == "tic_tac_toe"
    assert room["status"] == "waiting"
    assert room["players"] == []

    list_conn = get(build_conn(), ~p"/api/rooms")
    assert %{"rooms" => rooms} = json_response(list_conn, 200)
    assert Enum.any?(rooms, &(&1["room_id"] == room_id))

    show_conn = get(build_conn(), ~p"/api/rooms/#{room_id}")
    assert %{"room" => fetched} = json_response(show_conn, 200)
    assert fetched["room_id"] == room_id
  end

  test "POST /api/rooms rejects unknown game_id with 422", %{conn: conn} do
    conn = post(conn, ~p"/api/rooms", %{game_id: "unknown_game"})
    assert %{"error" => "unknown_game"} = json_response(conn, 422)
  end

  test "GET /api/rooms/:id returns 404 when room does not exist", %{conn: conn} do
    conn = get(conn, ~p"/api/rooms/DOES-NOT-EXIST")
    assert %{"error" => "room_not_found"} = json_response(conn, 404)
  end
end

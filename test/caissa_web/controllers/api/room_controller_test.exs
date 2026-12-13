defmodule CaissaWeb.Api.RoomControllerTest do
  use CaissaWeb.ConnCase, async: false

  alias Caissa.Room.Manager

  setup do
    original = Application.get_env(:caissa, :allowed_origins)
    on_exit(fn -> Application.put_env(:caissa, :allowed_origins, original) end)
    :ok
  end

  test "GET /api/games succeeds without Origin header and does not leak wildcard CORS", %{
    conn: conn
  } do
    conn = get(conn, ~p"/api/games")

    assert [] = get_resp_header(conn, "access-control-allow-origin")
    assert %{"games" => [game | _]} = json_response(conn, 200)
    assert game["id"] == "tic_tac_toe"
    assert game["min_players"] == 2
    assert game["max_players"] == 2
  end

  test "allows same-origin requests and echoes Access-Control-Allow-Origin", %{conn: conn} do
    Application.put_env(:caissa, :allowed_origins, [])

    conn =
      conn
      |> put_req_header("origin", "http://www.example.com")
      |> get(~p"/api/games")

    assert ["http://www.example.com"] = get_resp_header(conn, "access-control-allow-origin")
    assert %{"games" => _} = json_response(conn, 200)
  end

  test "rejects disallowed third-party Origin with 403 Forbidden on API and OPTIONS preflight", %{
    conn: conn
  } do
    Application.put_env(:caissa, :allowed_origins, ["https://trusted.example.com"])

    denied_conn =
      conn
      |> put_req_header("origin", "https://evil.example.com")
      |> post(~p"/api/rooms", %{game_id: "tic_tac_toe"})

    assert [] = get_resp_header(denied_conn, "access-control-allow-origin")
    assert %{"error" => "origin_not_allowed"} = json_response(denied_conn, 403)

    preflight_conn =
      build_conn()
      |> put_req_header("origin", "https://evil.example.com")
      |> options("/api/rooms")

    assert [] = get_resp_header(preflight_conn, "access-control-allow-origin")
    assert %{"error" => "origin_not_allowed"} = json_response(preflight_conn, 403)
  end

  test "allows whitelisted Origin on OPTIONS preflight and API requests", %{conn: conn} do
    Application.put_env(:caissa, :allowed_origins, ["https://trusted.example.com"])

    preflight_conn =
      conn
      |> put_req_header("origin", "https://trusted.example.com")
      |> options("/api/rooms")

    assert preflight_conn.status == 204

    assert ["https://trusted.example.com"] =
             get_resp_header(preflight_conn, "access-control-allow-origin")

    assert [methods] = get_resp_header(preflight_conn, "access-control-allow-methods")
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

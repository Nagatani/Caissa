defmodule CaissaWeb.Api.RoomControllerTest do
  use CaissaWeb.ConnCase, async: false

  alias Caissa.Room.Manager
  alias CaissaWeb.RateLimiter

  setup do
    original_origins = Application.get_env(:caissa, :allowed_origins)
    original_api_key = Application.get_env(:caissa, :api_key)
    original_rate_limit = Application.get_env(:caissa, :api_rate_limit)
    original_max_rooms = Application.get_env(:caissa, :max_rooms)
    RateLimiter.reset()

    on_exit(fn ->
      Application.put_env(:caissa, :allowed_origins, original_origins)
      Application.put_env(:caissa, :api_key, original_api_key)
      Application.put_env(:caissa, :api_rate_limit, original_rate_limit)
      Application.put_env(:caissa, :max_rooms, original_max_rooms)
      RateLimiter.reset()
    end)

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

  test "enforces API rate limit and returns 429 with retry-after header", %{conn: conn} do
    Application.put_env(:caissa, :api_rate_limit, limit: 2, window_ms: 60_000)

    assert json_response(get(conn, ~p"/api/games"), 200)
    assert json_response(get(build_conn(), ~p"/api/games"), 200)

    throttled = get(build_conn(), ~p"/api/games")
    assert %{"error" => "rate_limit_exceeded", "retry_after" => _} = json_response(throttled, 429)
    assert [_retry] = get_resp_header(throttled, "retry-after")
  end

  test "enforces optional api_key authentication when configured", %{conn: conn} do
    Application.put_env(:caissa, :api_key, "super-secret-key")

    # Missing key -> 401
    unauth = get(conn, ~p"/api/games")
    assert %{"error" => "unauthorized"} = json_response(unauth, 401)

    # Wrong key -> 401
    wrong =
      build_conn()
      |> put_req_header("authorization", "Bearer wrong-key")
      |> get(~p"/api/games")

    assert %{"error" => "unauthorized"} = json_response(wrong, 401)

    # Valid Bearer key -> 200
    valid_bearer =
      build_conn()
      |> put_req_header("authorization", "Bearer super-secret-key")
      |> get(~p"/api/games")

    assert %{"games" => _} = json_response(valid_bearer, 200)

    # Valid x-api-key -> 200
    valid_header =
      build_conn()
      |> put_req_header("x-api-key", "super-secret-key")
      |> get(~p"/api/games")

    assert %{"games" => _} = json_response(valid_header, 200)
  end

  test "POST /api/rooms returns 429 when max_rooms limit is reached", %{conn: conn} do
    current = Caissa.Room.Supervisor.count_rooms()
    Application.put_env(:caissa, :max_rooms, current)

    conn = post(conn, ~p"/api/rooms", %{game_id: "tic_tac_toe"})
    assert %{"error" => "max_rooms_reached"} = json_response(conn, 429)
  end
end

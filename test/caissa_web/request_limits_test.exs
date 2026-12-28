defmodule CaissaWeb.RequestLimitsTest do
  use CaissaWeb.ConnCase, async: false

  import Phoenix.ConnTest, except: [connect: 2, connect: 3]
  import Plug.Conn, except: [push: 2, push: 3]
  import Phoenix.ChannelTest, only: [connect: 3, subscribe_and_join: 4, push: 3, assert_reply: 3]
  import Phoenix.LiveViewTest, only: [live: 2, form: 3, render_submit: 1, has_element?: 3]

  alias Caissa.Room.{Manager, OwnerRegistry}
  alias CaissaWeb.{ClientIP, LobbyChannel, RateLimiter, UserSocket}

  @keys [:api_key, :api_rate_limit, :client_ip_header, :max_rooms_per_owner, :room_create_limit]

  setup do
    original = Enum.map(@keys, &{&1, Application.get_env(:caissa, &1)})
    existing = MapSet.new(Manager.list_rooms(), & &1.room_id)
    RateLimiter.reset()

    on_exit(fn ->
      Enum.each(original, fn {key, value} -> Application.put_env(:caissa, key, value) end)

      for room <- Manager.list_rooms(), room.room_id not in existing do
        Manager.close_room(room.room_id)
      end

      RateLimiter.reset()
    end)
  end

  defp resolve(headers, remote_ip \\ {203, 0, 113, 5}) do
    headers
    |> Enum.reduce(%{build_conn() | remote_ip: remote_ip}, fn {name, value}, conn ->
      %{conn | req_headers: conn.req_headers ++ [{name, value}]}
    end)
    |> ClientIP.put()
    |> Map.fetch!(:req_headers)
    |> ClientIP.get()
  end

  defp join_lobby(ip) do
    {:ok, socket} =
      connect(UserSocket, %{}, connect_info: %{x_headers: [{"x-caissa-client-ip", ip}]})

    {:ok, _reply, socket} = subscribe_and_join(socket, LobbyChannel, "lobby", %{})
    socket
  end

  describe "client IP" do
    test "ignores proxy headers and forged internal headers by default" do
      assert resolve([
               {"x-forwarded-for", "10.0.0.1"},
               {"fly-client-ip", "10.0.0.2"},
               {"x-caissa-client-ip", "10.0.0.3"}
             ]) == "203.0.113.5"
    end

    test "uses only the last entry of the configured header" do
      Application.put_env(:caissa, :client_ip_header, "x-forwarded-for")
      assert resolve([{"x-forwarded-for", "10.0.0.1, 198.51.100.7"}]) == "198.51.100.7"

      assert resolve([{"x-forwarded-for", "10.0.0.1"}, {"x-forwarded-for", "198.51.100.7"}]) ==
               "198.51.100.7"

      assert resolve([{"x-forwarded-for", "not-an-ip"}]) == "203.0.113.5"
    end

    test "groups IPv6 by /64 and unwraps IPv4-mapped addresses" do
      assert resolve([], {0x2001, 0xDB8, 1, 2, 3, 4, 5, 6}) ==
               resolve([], {0x2001, 0xDB8, 1, 2, 9, 9, 9, 9})

      assert resolve([], {0, 0, 0, 0, 0, 0xFFFF, 0xCB00, 0x7105}) == "203.0.113.5"
    end
  end

  test "changing x-forwarded-for does not bypass the API rate limit" do
    Application.put_env(:caissa, :api_rate_limit, limit: 2, window_ms: 60_000)

    statuses =
      for i <- 1..4 do
        build_conn()
        |> put_req_header("x-forwarded-for", "10.0.0.#{i}")
        |> get(~p"/api/games")
        |> Map.fetch!(:status)
      end

    assert statuses == [200, 200, 429, 429]
  end

  test "failed API keys are rate limited over REST and WebSocket" do
    Application.put_env(:caissa, :api_key, "secret")
    Application.put_env(:caissa, :api_rate_limit, limit: 2, window_ms: 60_000)
    assert for(_ <- 1..3, do: get(build_conn(), ~p"/api/games").status) == [401, 401, 429]

    info = [connect_info: %{x_headers: [{"x-caissa-client-ip", "198.51.100.1"}]}]
    other = [connect_info: %{x_headers: [{"x-caissa-client-ip", "198.51.100.2"}]}]
    for _ <- 1..10, do: assert(:error = connect(UserSocket, %{"api_key" => "bad"}, info))

    assert :error = connect(UserSocket, %{"api_key" => "secret"}, info)
    assert {:ok, _} = connect(UserSocket, %{"api_key" => "secret"}, other)
  end

  test "room creation rate is shared by Channels and REST, separately per IP" do
    Application.put_env(:caissa, :room_create_limit, limit: 2)
    socket = join_lobby("127.0.0.1")

    assert_reply push(socket, "create_room", %{}), :ok, _
    assert build_conn() |> post(~p"/api/rooms", %{}) |> json_response(201)
    assert_reply push(socket, "create_room", %{}), :error, %{reason: "rate_limit_exceeded"}

    assert build_conn() |> post(~p"/api/rooms", %{}) |> json_response(429) ==
             %{"error" => "rate_limit_exceeded"}

    assert_reply push(join_lobby("198.51.100.9"), "create_room", %{}), :ok, _
  end

  test "concurrent rooms per IP are limited and freed when a room closes" do
    Application.put_env(:caissa, :max_rooms_per_owner, 1)
    socket = join_lobby("198.51.100.20")

    assert_reply push(socket, "create_room", %{}), :ok, %{room_id: room_id}

    assert_reply push(socket, "create_room", %{}), :error, %{
      reason: "max_rooms_per_owner_reached"
    }

    [{pid, _}] = Registry.lookup(OwnerRegistry, "198.51.100.20")
    ref = Process.monitor(pid)
    Manager.close_room(room_id)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}
    # Let the registry process the room's exit
    for {_, partition, _, _} <- Supervisor.which_children(OwnerRegistry),
        do: :sys.get_state(partition)

    assert_reply push(socket, "create_room", %{}), :ok, _
  end

  test "the LiveView lobby shares the same limit", %{conn: conn} do
    Application.put_env(:caissa, :room_create_limit, limit: 1)
    assert build_conn() |> post(~p"/api/rooms", %{}) |> json_response(201)

    {:ok, view, _html} = live(conn, ~p"/")
    view |> form("#create-room-form", lobby: %{game_id: "tic_tac_toe"}) |> render_submit()
    assert has_element?(view, "#flash-error", "上限")
  end
end

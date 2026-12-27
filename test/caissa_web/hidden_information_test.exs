defmodule CaissaWeb.HiddenInformationTest do
  use CaissaWeb.ChannelCase, async: false

  alias Caissa.Room.Manager
  alias Caissa.Support.SecretGame
  alias CaissaWeb.{LobbyChannel, RoomChannel, UserSocket}

  test "picks do not leak through room channels, the lobby, or REST" do
    {:ok, _, _} =
      UserSocket |> socket(nil, %{}) |> subscribe_and_join(LobbyChannel, "lobby", %{})

    {:ok, room_id} = Manager.create_room(game_module: SecretGame)
    on_exit(fn -> Manager.close_room(room_id) end)

    [{a_id, a}, {_, _b}, {_, _c}] =
      for name <- ~w(a b c) do
        {:ok, reply, socket} =
          UserSocket
          |> socket(nil, %{})
          |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => name})

        {reply.player_id, socket}
      end

    {:ok, _} = Manager.perform_action(room_id, a_id, :extend)
    {:ok, _} = Manager.perform_action(room_id, a_id, {:pick, 7})
    _ = :sys.get_state(a.channel_pid)

    # The picking player's channel sees the number; the other two see a placeholder
    assert_push "room_updated", %{room: %{game_state: %{picks: %{^a_id => 7}}}}

    for _ <- 1..2,
        do: assert_push("room_updated", %{room: %{game_state: %{picks: %{^a_id => :hidden}}}})

    refute_push "room_updated", %{room: %{game_state: %{picks: %{^a_id => 7}}}}

    conn = Phoenix.ConnTest.build_conn()

    for path <- ["/api/rooms", "/api/rooms/#{room_id}"] do
      body = conn |> Phoenix.ConnTest.dispatch(@endpoint, :get, path) |> Map.fetch!(:resp_body)
      assert body =~ ~s("#{a_id}":"hidden")
      refute body =~ ~s("#{a_id}":7)
    end
  end
end

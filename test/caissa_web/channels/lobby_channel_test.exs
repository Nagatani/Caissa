defmodule CaissaWeb.LobbyChannelTest do
  use CaissaWeb.ChannelCase, async: false

  alias Caissa.Room.Manager
  alias CaissaWeb.LobbyChannel
  alias CaissaWeb.UserSocket

  test "joins lobby, creates room, and receives real-time room_updated and room_closed pushes" do
    {:ok, reply, socket} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(LobbyChannel, "lobby", %{})

    assert is_list(reply.games)
    assert is_list(reply.rooms)

    assert_reply push(socket, "no_such_event", %{}), :error, %{reason: "unknown_event"}

    ref = push(socket, "create_room", %{"game_id" => "tic_tac_toe"})
    assert_reply ref, :ok, %{room_id: room_id, room: %{status: "waiting"}}
    on_exit(fn -> Manager.close_room(room_id) end)

    assert_push "room_updated", %{room: %{room_id: ^room_id, status: "waiting"}}
    refute_push "room_updated", %{room: %{room_id: ^room_id}}

    assert :ok = Manager.close_room(room_id)
    assert_push "room_closed", %{room_id: ^room_id}
    refute_push "room_closed", %{room_id: ^room_id}
  end
end

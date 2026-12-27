defmodule CaissaWeb.RoomChannelTest do
  use CaissaWeb.ChannelCase, async: false

  alias Caissa.Room.Manager
  alias CaissaWeb.RoomChannel
  alias CaissaWeb.UserSocket

  defp create_test_room do
    room_id = "CHAN-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room(room_id: room_id)
    on_exit(fn -> Manager.close_room(room_id) end)
    room_id
  end

  test "four external clients play in turn, and the match goes on after one leaves" do
    {:ok, room_id} = Manager.create_room(game_id: "color_reversi")
    on_exit(fn -> Manager.close_room(room_id) end)

    clients =
      for name <- ~w(A B C D) do
        {:ok, reply, socket} =
          UserSocket
          |> socket(nil, %{})
          |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => name})

        {reply.player_id, socket}
      end

    ids = Enum.map(clients, &elem(&1, 0))

    for {{id, socket}, index} <- Enum.with_index(clients) do
      {:ok, room} = Manager.get_room_state(room_id)
      assert Caissa.Games.active_players(room) == [id]

      payload = %{"type" => "place", "position" => hd(room.game_state.valid_moves)}
      ref = push(socket, "action", payload)
      next = Enum.at(ids, rem(index + 1, 4))
      assert_reply ref, :ok, %{room: %{active_players: [^next], timers: [%{name: "turn"}]}}
    end

    [{_, first} | _] = clients
    second = Enum.at(ids, 1)
    ref = push(first, "leave", %{})
    assert_reply ref, :ok, %{room: %{status: "playing", active_players: [^second]}}
  end

  test "the host manages bots over the channel" do
    {:ok, room_id} = Manager.create_room(game_id: "number_pick")
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, _reply, host} =
      UserSocket |> socket(nil, %{}) |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{})

    ref = push(host, "add_bot", %{})
    assert_reply ref, :ok, %{room: %{players: [%{is_bot: false}, %{is_bot: true, id: bot_id}]}}

    ref = push(host, "remove_bot", %{})
    assert_reply ref, :error, %{reason: "invalid_params"}
    ref = push(host, "remove_bot", %{"player_id" => bot_id})
    assert_reply ref, :ok, %{room: %{players: [%{is_bot: false}]}}
  end

  test "two external channel clients play a full Tic-Tac-Toe match, 3rd spectates, and rematch resets" do
    room_id = create_test_room()

    # Player 1 joins
    {:ok, reply1, socket1} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => "Alice"})

    assert reply1.role_mode == "player"
    assert reply1.room.status == "waiting"
    p1_id = reply1.player_id

    # Player 2 joins -> game starts
    {:ok, reply2, socket2} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => "Bob"})

    assert reply2.role_mode == "player"
    assert reply2.room.status == "playing"
    assert reply2.room.game_state.board == List.duplicate(nil, 9)
    assert reply2.room.game_state.current_turn == p1_id

    # Player 1 receives broadcast of Player 2 joining
    assert_push "room_updated", %{room: %{status: "playing"}}

    # Third client joins as spectator
    {:ok, spec_reply, spec_socket} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => "Watcher"})

    assert spec_reply.role_mode == "spectator"

    # Spectator cannot send actions
    spec_ref = push(spec_socket, "action", %{"type" => "place", "position" => 0})
    assert_reply spec_ref, :error, %{reason: "spectator_cannot_act"}

    # Play winning sequence for Player 1: 0, 1, 2
    ref = push(socket1, "action", %{"type" => "place", "position" => 0})
    assert_reply ref, :ok, %{room: %{game_state: %{board: ["x" | _]}}}

    ref = push(socket2, "action", %{"type" => "place", "position" => 3})
    assert_reply ref, :ok, %{room: %{status: "playing"}}

    ref = push(socket1, "action", %{"type" => "place", "position" => 1})
    assert_reply ref, :ok, %{room: %{status: "playing"}}

    ref = push(socket2, "action", %{"type" => "place", "position" => 4})
    assert_reply ref, :ok, %{room: %{status: "playing"}}

    ref = push(socket1, "action", %{"type" => "place", "position" => 2})

    assert_reply ref, :ok, %{
      room: %{
        status: "finished",
        game_result: %{type: "winner", winner_id: ^p1_id},
        game_state: %{winning_line: [0, 1, 2]}
      }
    }

    # Reset for rematch
    reset_ref = push(socket1, "reset", %{})

    assert_reply reset_ref, :ok, %{
      room: %{
        status: "playing",
        game_result: %{type: "ongoing"},
        game_state: %{move_count: 0}
      }
    }
  end

  test "pushes each room update and close exactly once" do
    room_id = create_test_room()

    {:ok, _reply, socket} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => "Alice"})

    # The joiner's own join is broadcast too
    assert_push "room_updated", %{room: %{status: "waiting"}}

    {:ok, _} = Manager.join_room(room_id, %{id: "p2", name: "Bob"})
    _ = :sys.get_state(socket.channel_pid)
    assert_push "room_updated", %{room: %{status: "playing"}}
    refute_push "room_updated", _

    :ok = Manager.close_room(room_id)
    _ = :sys.get_state(socket.channel_pid)
    assert_push "room_closed", %{room_id: ^room_id}
    refute_push "room_closed", _
  end

  test "host starts, a player leaves, and unknown events are rejected" do
    room_id = "MULTI-#{System.unique_integer([:positive])}"

    {:ok, ^room_id} =
      Manager.create_room(room_id: room_id, game_module: Caissa.Support.MultiGame)

    on_exit(fn -> Manager.close_room(room_id) end)

    [{host_id, host}, {_, guest}, {_, _third}] =
      for name <- ~w(Host Guest Third) do
        {:ok, reply, socket} =
          UserSocket
          |> socket(nil, %{})
          |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => name})

        assert reply.room.status == "waiting"
        {reply.player_id, socket}
      end

    assert_reply push(guest, "start", %{}), :error, %{reason: "not_host"}

    assert_reply push(host, "start", %{}), :ok, %{
      room: %{status: "playing", host_id: ^host_id, players: [%{presence: "connected"}, _, _]}
    }

    {:ok, late, _socket} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{})

    assert late.role_mode == "spectator"

    assert_reply push(guest, "leave", %{}), :ok, %{
      room: %{status: "playing", players: [_, %{presence: "left"}, _]}
    }

    assert_reply push(guest, "action", %{}), :error, %{reason: "spectator_cannot_act"}
    assert_reply push(host, "no_such_event", %{}), :error, %{reason: "unknown_event"}
  end

  test "returns room_not_found when joining nonexistent room" do
    assert {:error, %{reason: "room_not_found"}} =
             UserSocket
             |> socket(nil, %{})
             |> subscribe_and_join(RoomChannel, "room:NO-SUCH-ROOM", %{})
  end

  test "prevents player_id spoofing and allows signed reconnect_token reconnection" do
    room_id = create_test_room()

    {:ok, reply1, socket1} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => "Alice"})

    {:ok, _reply2, _socket2} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{"name" => "Bob"})

    # Mid-game reset is rejected
    mid_reset = push(socket1, "reset", %{})
    assert_reply mid_reset, :error, %{reason: "game_not_finished"}

    # Attacker tries to spoof Alice's public player_id -> ignored, becomes spectator
    {:ok, spoof_reply, spoof_socket} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{
        "player_id" => reply1.player_id,
        "name" => "Attacker"
      })

    assert spoof_reply.role_mode == "spectator"
    assert spoof_reply.player_id != reply1.player_id

    spoof_act = push(spoof_socket, "action", %{"type" => "place", "position" => 0})
    assert_reply spoof_act, :error, %{reason: "spectator_cannot_act"}

    # Legitimate reconnect with signed reconnect_token keeps Alice's player_id
    {:ok, rejoin_reply, _rejoin_socket} =
      UserSocket
      |> socket(nil, %{})
      |> subscribe_and_join(RoomChannel, "room:#{room_id}", %{
        "reconnect_token" => reply1.reconnect_token,
        "name" => "Alice"
      })

    assert rejoin_reply.role_mode == "player"
    assert rejoin_reply.player_id == reply1.player_id
  end

  test "UserSocket enforces optional api_key when configured" do
    original = Application.get_env(:caissa, :api_key)
    on_exit(fn -> Application.put_env(:caissa, :api_key, original) end)

    Application.put_env(:caissa, :api_key, "ws-secret")

    assert :error = connect(UserSocket, %{})
    assert :error = connect(UserSocket, %{"api_key" => "wrong"})
    assert {:ok, _socket} = connect(UserSocket, %{"api_key" => "ws-secret"})
  end
end

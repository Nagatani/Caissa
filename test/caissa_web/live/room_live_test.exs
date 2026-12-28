defmodule CaissaWeb.RoomLiveTest do
  use CaissaWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Caissa.Room.Manager

  defp setup_room do
    room_id = "LIVE-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room(room_id: room_id)
    on_exit(fn -> Manager.close_room(room_id) end)
    room_id
  end

  test "two tabs play a full Tic-Tac-Toe match in real time and reset for rematch", %{conn: conn} do
    room_id = setup_room()

    # Player 1 opens room
    {:ok, view1, _html} = live(conn, ~p"/rooms/#{room_id}?name=Alice")
    assert has_element?(view1, "#board-waiting")
    assert has_element?(view1, "#room-id-badge")
    assert has_element?(view1, "#player-slot-1", "Alice")

    # Player 2 opens the same clean room URL in a second tab
    {:ok, view2, _html} = live(build_conn(), ~p"/rooms/#{room_id}?name=Bob")
    assert has_element?(view2, "#player-slot-2", "Bob")

    # Sync view1 after PubSub broadcast
    assert has_element?(view1, "#player-slot-2", "Bob")

    # Third visitor enters spectator mode
    {:ok, spectator_view, _html} = live(build_conn(), ~p"/rooms/#{room_id}")
    assert has_element?(spectator_view, "#spectator-badge")

    # Play winning sequence for Player 1 (X): 0, 1, 2
    assert_push_event(view1, "caissa:turn", %{})
    view1 |> element("#cell-0") |> render_click()
    assert_push_event(view2, "caissa:turn", %{})
    refute_push_event(spectator_view, "caissa:turn", %{}, 10)
    assert has_element?(view2, "#cell-0", "×")
    assert has_element?(spectator_view, "#cell-0", "×")

    view2 |> element("#cell-3") |> render_click()
    assert has_element?(view1, "#cell-3", "○")

    view1 |> element("#cell-1") |> render_click()
    view2 |> element("#cell-4") |> render_click()
    view1 |> element("#cell-2") |> render_click()

    assert_push_event(view1, "caissa:finished", %{result: "win"})
    assert_push_event(view2, "caissa:finished", %{result: "lose"})
    assert_push_event(spectator_view, "caissa:finished", %{result: "over"})

    # Both players see victory and reset button
    assert has_element?(view1, "#reset-room-btn")
    assert has_element?(view2, "#reset-room-btn")
    refute has_element?(spectator_view, "#reset-room-btn")

    # A spectator cannot start the rematch even by sending the event directly
    render_click(spectator_view, "reset_game", %{})
    assert {:ok, %{status: :finished}} = Manager.get_room_state(room_id)

    # Reset room for rematch
    view1 |> element("#reset-room-btn") |> render_click()

    # Board is cleared on both views
    refute has_element?(view1, "#reset-room-btn")
    refute has_element?(view2, "#reset-room-btn")
    assert has_element?(view1, "#cell-0.cell:not(.x):not(.o)")
    assert has_element?(view2, "#cell-0.cell:not(.x):not(.o)")
  end

  defp reload(conn, room_id, token) do
    conn
    |> put_connect_params(%{"caissa_seats" => %{room_id => token}})
    |> live(~p"/rooms/#{room_id}")
  end

  test "reloading returns to the same seat instead of taking a second one", %{conn: conn} do
    room_id = setup_room()
    {:ok, view1, _html} = live(conn, ~p"/rooms/#{room_id}?name=Alice")
    assert_push_event(view1, "caissa:seat", %{room_id: ^room_id, token: token})
    GenServer.stop(view1.pid)

    {:ok, view1, _html} = reload(build_conn(), room_id, token)
    assert has_element?(view1, "#player-slot-1", "Alice")
    assert {:ok, %{status: :waiting, players: [_]}} = Manager.get_room_state(room_id)

    {:ok, view2, _html} = live(build_conn(), ~p"/rooms/#{room_id}?name=Bob")
    refute has_element?(view2, "#spectator-badge")
    view1 |> element("#cell-0") |> render_click()
    assert has_element?(view2, "#cell-0", "×")
  end

  test "a seat token from another room is not accepted", %{conn: conn} do
    room_id = setup_room()
    token = CaissaWeb.Seat.sign(@endpoint, "OTHER", "p1")
    {:ok, _} = Manager.join_room(room_id, %{id: "p1", name: "Alice"})
    {:ok, _} = Manager.join_room(room_id, %{id: "p2", name: "Bob"})

    {:ok, view, _html} = reload(conn, room_id, token)
    assert has_element?(view, "#spectator-badge")
  end

  test "leaving during a match gives the opponent the win", %{conn: conn} do
    room_id = setup_room()
    {:ok, view1, _html} = live(conn, ~p"/rooms/#{room_id}?name=Alice")
    {:ok, view2, _html} = live(build_conn(), ~p"/rooms/#{room_id}?name=Bob")

    view1 |> element("#leave-room-btn") |> render_click()
    assert_redirect(view1, "/")
    assert has_element?(view2, "#game-status-banner", "あなたの勝利です")
    assert has_element?(view2, "#player-presence-1", "退出")
  end

  test "three players start early, take turns, and one leaves", %{conn: conn} do
    {:ok, room_id} = Manager.create_room(game_id: "color_reversi")
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, host, _html} = live(conn, ~p"/rooms/#{room_id}?name=Host")
    refute has_element?(host, "#start-game-btn")

    [second, third] =
      for name <- ~w(Second Third) do
        {:ok, view, _html} = live(build_conn(), ~p"/rooms/#{room_id}?name=#{name}")
        view
      end

    refute has_element?(second, "#start-game-btn")
    render_click(second, "start_game", %{})
    assert has_element?(second, "#flash-error", "ホスト")

    host |> element("#start-game-btn") |> render_click()
    assert has_element?(host, "#turn-message", "あなたの番です")
    assert has_element?(second, "#turn-message", "Host さんの番です")
    assert has_element?(third, "#timer-turn[data-remaining-ms]")
    assert has_element?(third, "#player-slot-3")
    refute has_element?(third, "#player-slot-4")

    {:ok, room} = Manager.get_room_state(room_id)
    move = hd(room.game_state.valid_moves)
    host |> element("#cell-#{move}") |> render_click()
    assert has_element?(third, "#cell-#{move}", "●")
    assert has_element?(second, "#turn-message", "あなたの番です")

    second |> element("#leave-room-btn") |> render_click()
    assert has_element?(third, "#turn-message", "あなたの番です")

    third |> element("#leave-room-btn") |> render_click()
    assert has_element?(host, "#game-rankings li:nth-child(1)", "Host")
    assert has_element?(host, "#game-rankings li:nth-child(2)", "Third")
    assert has_element?(host, "#game-rankings li:nth-child(3)", "Second")
  end

  test "simultaneous picks stay hidden until everyone has chosen", %{conn: conn} do
    {:ok, room_id} = Manager.create_room(game_id: "number_pick")
    on_exit(fn -> Manager.close_room(room_id) end)

    [a, b, c] =
      for name <- ~w(A B C) do
        {:ok, view, _html} = live(conn, ~p"/rooms/#{room_id}?name=#{name}")
        view
      end

    a |> element("#start-game-btn") |> render_click()
    {:ok, spectator, _html} = live(conn, ~p"/rooms/#{room_id}?name=Late")
    a |> element("#pick-4") |> render_click()

    assert has_element?(a, "#pick-4[aria-pressed=true]")
    assert has_element?(b, "#number-pick-scores", "選択済み")
    refute has_element?(b, "#pick-4[aria-pressed=true]")
    refute has_element?(spectator, "#number-pick-scores td", "4")
    assert has_element?(b, "#turn-message", "あなたの番です")
    assert has_element?(a, "#turn-message", "他の2人を待っています")

    b |> element("#pick-2") |> render_click()
    c |> element("#pick-2") |> render_click()

    assert has_element?(spectator, "#number-pick-scores td", "4")
    assert has_element?(b, "#number-pick-scores tr:first-child", "+4")
    assert has_element?(b, "#timer-reveal")
  end

  test "chess asks which piece to promote to", %{conn: conn} do
    {:ok, room_id} = Manager.create_room(game_id: "chess")
    on_exit(fn -> Manager.close_room(room_id) end)
    {:ok, white, _html} = live(conn, ~p"/rooms/#{room_id}?name=White")
    {:ok, black, _html} = live(conn, ~p"/rooms/#{room_id}?name=Black")

    # h-pawn captures its way to g8, then promotes on h8: h4 g5 hxg5 a6 g6 a5 gxh7 a4
    moves = [{55, 39}, {14, 30}, {39, 30}, {8, 16}, {30, 22}, {16, 24}, {22, 15}, {24, 32}]

    for {{from, to}, index} <- Enum.with_index(moves) do
      view = if rem(index, 2) == 0, do: white, else: black
      view |> element("#cell-#{from}") |> render_click()
      view |> element("#cell-#{to}") |> render_click()
    end

    white |> element("#cell-15") |> render_click()
    white |> element("#cell-6") |> render_click()
    assert has_element?(white, "#chess-promotion")

    white |> element("#promote-knight") |> render_click()
    refute has_element?(white, "#chess-promotion")
    assert has_element?(black, "#cell-6", "♘")
  end

  test "chess highlights the king that was checkmated", %{conn: conn} do
    {:ok, room_id} = Manager.create_room(game_id: "chess")
    on_exit(fn -> Manager.close_room(room_id) end)
    {:ok, view, _html} = live(conn, ~p"/rooms/#{room_id}?name=White")
    {:ok, _black, _html} = live(conn, ~p"/rooms/#{room_id}?name=Black")

    {:ok, %{players: [white, black]}} = Manager.get_room_state(room_id)

    for {player, from, to} <- [{white, 53, 45}, {black, 12, 28}, {white, 54, 38}, {black, 3, 39}] do
      {:ok, _room} = Manager.perform_action(room_id, player.id, {:move, from, to})
    end

    assert has_element?(view, "#chess-end-reason", "チェックメイト")
    assert has_element?(view, "#cell-60.checked")
    refute has_element?(view, "#cell-4.checked")
  end

  test "the host adds and removes bots", %{conn: conn} do
    {:ok, room_id} = Manager.create_room(game_id: "number_pick")
    on_exit(fn -> Manager.close_room(room_id) end)

    # Before the page connects nobody is seated, so nobody is the host
    refute conn |> get(~p"/rooms/#{room_id}") |> html_response(200) =~ "add-bot-btn"
    {:ok, host, _html} = live(conn, ~p"/rooms/#{room_id}?name=Host")
    {:ok, guest, _html} = live(conn, ~p"/rooms/#{room_id}?name=Guest")
    refute has_element?(guest, "#add-bot-btn")

    host |> element("#add-bot-btn") |> render_click()
    assert has_element?(guest, "#player-slot-3", "ボット")
    refute has_element?(guest, "#remove-bot-3")

    host |> element("#remove-bot-3") |> render_click()
    refute has_element?(host, "#player-slot-3", "ボット")

    host |> element("#add-bot-btn") |> render_click()
    host |> element("#start-game-btn") |> render_click()
    refute has_element?(host, "#add-bot-btn")
    refute has_element?(host, "#remove-bot-3")
  end

  test "redirects to lobby when visiting a nonexistent room", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/", flash: %{"error" => _}}}} =
             live(conn, ~p"/rooms/NO-SUCH-ROOM")
  end

  test "renders Reversi board and synchronizes disc placement between two tabs", %{conn: conn} do
    room_id = "REV-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room(room_id: room_id, game_id: "reversi")
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, view1, _} = live(conn, ~p"/rooms/#{room_id}?name=BlackPlayer")
    {:ok, view2, _} = live(build_conn(), ~p"/rooms/#{room_id}?name=WhitePlayer")

    assert has_element?(view1, "#reversi-board")
    assert has_element?(view1, "#reversi-scores")

    # Black plays pos 19 -> score updates to 4:1 on both views
    view1 |> element("#cell-19") |> render_click()
    assert has_element?(view2, "#reversi-scores", "4")
  end

  test "renders Chess board and plays a two-click move between two tabs", %{conn: conn} do
    room_id = "CHS-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room(room_id: room_id, game_id: "chess")
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, view1, _} = live(conn, ~p"/rooms/#{room_id}?name=WhitePlayer")
    {:ok, view2, _} = live(build_conn(), ~p"/rooms/#{room_id}?name=BlackPlayer")

    assert has_element?(view1, "#chess-board")
    assert has_element?(view2, "#chess-board")

    # White selects e2 pawn (pos 52) then moves to e4 (pos 36)
    view1 |> element("#cell-52") |> render_click()
    view1 |> element("#cell-36") |> render_click()

    assert has_element?(view2, "#cell-36", "♙")
  end

  test "renders Connect Four board and drops disc into lowest row across two tabs", %{conn: conn} do
    room_id = "C4-#{System.unique_integer([:positive])}"
    {:ok, ^room_id} = Manager.create_room(room_id: room_id, game_id: "connect_four")
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, view1, _} = live(conn, ~p"/rooms/#{room_id}?name=RedPlayer")
    {:ok, view2, _} = live(build_conn(), ~p"/rooms/#{room_id}?name=YellowPlayer")

    assert has_element?(view1, "#connect-four-board")
    assert has_element?(view2, "#connect-four-board")

    # Click top cell of column 3 (pos 3) -> disc lands at bottom cell (row 5, col 3 = pos 38)
    view1 |> element("#cell-3") |> render_click()
    assert has_element?(view2, "#cell-38 .disc.red")
  end
end

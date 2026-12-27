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
    assert has_element?(view1, "#tic-tac-toe-board")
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
    view1 |> element("#cell-0") |> render_click()
    assert has_element?(view2, "#cell-0", "×")
    assert has_element?(spectator_view, "#cell-0", "×")

    view2 |> element("#cell-3") |> render_click()
    assert has_element?(view1, "#cell-3", "○")

    view1 |> element("#cell-1") |> render_click()
    view2 |> element("#cell-4") |> render_click()
    view1 |> element("#cell-2") |> render_click()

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
    assert has_element?(view1, "#cell-0", "空")
    assert has_element?(view2, "#cell-0", "空")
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
    assert has_element?(view2, "#cell-38 span.from-rose-400")
  end
end

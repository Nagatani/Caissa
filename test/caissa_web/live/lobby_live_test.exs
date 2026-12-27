defmodule CaissaWeb.LobbyLiveTest do
  use CaissaWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Caissa.Room.Manager

  test "renders lobby and updates room list in real time via PubSub", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#create-room-form")
    assert has_element?(view, "#rooms-list")

    room_id = "LOBBY-#{System.unique_integer([:positive])}"
    on_exit(fn -> Manager.close_room(room_id) end)

    {:ok, ^room_id} = Manager.create_room(room_id: room_id, creator: %{id: "p1", name: "Alice"})

    # LobbyLive receives PubSub broadcast and renders the new room
    assert has_element?(view, "#room-#{room_id}")
    assert has_element?(view, "#join-room-#{room_id}")
  end

  test "updates one room in place, lists new rooms first, and removes closed ones", %{conn: conn} do
    [first, second] =
      for _ <- 1..2 do
        {:ok, room_id} = Manager.create_room([])
        on_exit(fn -> Manager.close_room(room_id) end)
        room_id
      end

    {:ok, view, _html} = live(conn, ~p"/")
    {:ok, third} = Manager.create_room([])
    on_exit(fn -> Manager.close_room(third) end)
    {:ok, _room} = Manager.join_room(first, %{id: "p1", name: "Alice"})

    assert has_element?(view, "#room-#{first}", "Alice")
    assert has_element?(view, "#room-#{third} ~ #room-#{second} ~ #room-#{first}")

    :ok = Manager.close_room(second)
    refute has_element?(view, "#room-#{second}")
    assert has_element?(view, "#room-#{third} ~ #room-#{first}")
  end

  test "creates a new room from the lobby form and navigates to room view", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    {:error, {:live_redirect, %{to: redirect_path}}} =
      view
      |> form("#create-room-form", lobby: %{player_name: "Alice", game_id: "tic_tac_toe"})
      |> render_submit()

    assert redirect_path =~ "/rooms/"
    [_, rest] = String.split(redirect_path, "/rooms/")
    [room_id | _] = String.split(rest, "?")
    on_exit(fn -> Manager.close_room(room_id) end)

    assert {:ok, _state} = Manager.get_room_state(room_id)
  end
end

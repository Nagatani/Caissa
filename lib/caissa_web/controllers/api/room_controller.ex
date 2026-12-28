defmodule CaissaWeb.API.RoomController do
  use CaissaWeb, :controller

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias CaissaWeb.ClientIP
  alias CaissaWeb.RoomCreation
  alias CaissaWeb.RoomSerializer

  def index(conn, _params) do
    rooms =
      Manager.list_rooms()
      |> Enum.map(&RoomSerializer.serialize_room/1)

    json(conn, %{rooms: rooms})
  end

  def show(conn, %{"id" => room_id}) do
    case Manager.get_room_state(room_id) do
      {:ok, snapshot} ->
        json(conn, %{room: RoomSerializer.serialize_room(snapshot)})

      {:error, :room_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "room_not_found"})
    end
  end

  def create(conn, params) do
    default_game_id = Games.metadata(Games.default_game()).id
    game_id = Map.get(params, "game_id", default_game_id)

    with {:ok, room_id} <- RoomCreation.create(ClientIP.resolve(conn), game_id),
         {:ok, snapshot} <- Manager.get_room_state(room_id) do
      conn
      |> put_status(:created)
      |> json(%{
        room_id: room_id,
        room: RoomSerializer.serialize_room(snapshot)
      })
    else
      {:error, reason}
      when reason in [:max_rooms_reached, :max_rooms_per_owner_reached, :rate_limit_exceeded] ->
        conn
        |> put_status(:too_many_requests)
        |> json(%{error: Atom.to_string(reason)})

      {:error, :unknown_game} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "unknown_game"})

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: RoomSerializer.format_error(reason)})
    end
  end
end

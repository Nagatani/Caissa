defmodule CaissaWeb.Api.GameController do
  use CaissaWeb, :controller

  alias Caissa.Games
  alias CaissaWeb.RoomSerializer

  def index(conn, _params) do
    games =
      Games.list_games()
      |> Enum.map(&RoomSerializer.serialize_game/1)

    json(conn, %{games: games})
  end
end

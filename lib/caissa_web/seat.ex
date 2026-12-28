defmodule CaissaWeb.Seat do
  @moduledoc """
  Player identity shared by LiveView and Channel clients.

  `player_id` is public (it appears in every room snapshot), so a client proves it owns
  a seat with a signed token issued when it joined. The token is only valid for that room.
  """

  @salt "caissa_room_player_v1"
  # Must outlive a long match; the room itself closes after 30 idle minutes
  @max_age_seconds 86_400
  @random_titles ~w(Knight Rook Bishop Queen King Pawn Tactician Strategist)
  @max_name_length 24

  @doc """
  Builds the player to join a room with, from an optional token and requested name.

  `context` is the socket, or anything else `Phoenix.Token` can read the secret of the
  endpoint from. With a valid token and no name, the name is left empty so the room keeps the current one.
  """
  @spec player(Phoenix.Token.context(), String.t(), term(), term()) :: %{
          id: String.t(),
          name: String.t()
        }
  def player(context, room_id, token, name) do
    case verify(context, room_id, token) do
      {:ok, player_id} -> %{id: player_id, name: clean_name(name)}
      :error -> %{id: generate_id(), name: resolve_name(name)}
    end
  end

  @spec sign(Phoenix.Token.context(), String.t(), String.t()) :: String.t()
  def sign(context, room_id, player_id) do
    Phoenix.Token.sign(context, @salt, %{room_id: room_id, player_id: player_id})
  end

  @doc "Trims a requested name, falling back to a random one."
  @spec resolve_name(term()) :: String.t()
  def resolve_name(name) do
    case clean_name(name) do
      "" -> "#{Enum.random(@random_titles)}-#{Enum.random(10..99)}"
      cleaned -> cleaned
    end
  end

  defp clean_name(name) when is_binary(name) do
    name |> String.trim() |> String.slice(0, @max_name_length)
  end

  defp clean_name(_), do: ""

  defp verify(context, room_id, token) when is_binary(token) and token != "" do
    case Phoenix.Token.verify(context, @salt, token, max_age: @max_age_seconds) do
      {:ok, %{room_id: ^room_id, player_id: player_id}} when is_binary(player_id) ->
        {:ok, player_id}

      _ ->
        :error
    end
  end

  defp verify(_context, _room_id, _token), do: :error

  defp generate_id, do: "p_" <> Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)
end

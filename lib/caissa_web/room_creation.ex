defmodule CaissaWeb.RoomCreation do
  @moduledoc """
  Single entry point for creating rooms on behalf of a remote client.

  REST, Channels, and LiveView all go through here so that the per-IP creation rate
  and the per-IP concurrent room limit apply equally.
  """

  alias Caissa.Room.Manager
  alias CaissaWeb.RateLimiter

  @default_limit 20
  @default_window_ms :timer.minutes(1)

  @spec create(String.t(), term()) :: {:ok, String.t()} | {:error, term()}
  def create(client_ip, game_id) when is_binary(client_ip) do
    config = Application.get_env(:caissa, :room_create_limit) || []
    limit = Keyword.get(config, :limit, @default_limit)
    window_ms = Keyword.get(config, :window_ms, @default_window_ms)

    case RateLimiter.check_rate(:create_room, client_ip, limit, window_ms) do
      {:allow, _count} -> Manager.create_room(game_id: game_id, owner: client_ip)
      {:deny, _retry_after} -> {:error, :rate_limit_exceeded}
    end
  end
end

defmodule CaissaWeb.Plugs.ApiAuth do
  @moduledoc """
  Optional API key authentication plug for Caissa's REST JSON API.

  Configured via `:caissa, :api_key` (or `CAISSA_API_KEY` env var in `config/runtime.exs`).

    * When `nil` or empty (default): passes through without requiring a key.
    * When configured: requires `Authorization: Bearer <key>` or `x-api-key: <key>`
      compared in constant time via `Plug.Crypto.secure_compare/2`. Rejects
      unauthenticated requests with `401 Unauthorized`.
  """

  import Plug.Conn

  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case configured_api_key() do
      nil ->
        conn

      expected_key ->
        provided_key = extract_provided_key(conn)

        if valid_key?(provided_key, expected_key) do
          conn
        else
          conn
          |> put_resp_content_type("application/json")
          |> send_resp(:unauthorized, Jason.encode!(%{error: "unauthorized"}))
          |> halt()
        end
    end
  end

  @doc """
  Validates a provided API key against the configured `:caissa, :api_key`.
  Returns `true` if no API key is configured or if the key matches in constant time.
  """
  @spec authorized?(String.t() | nil) :: boolean()
  def authorized?(provided_key) do
    case configured_api_key() do
      nil -> true
      expected_key -> valid_key?(provided_key, expected_key)
    end
  end

  defp configured_api_key do
    case Application.get_env(:caissa, :api_key) do
      key when is_binary(key) and key != "" -> key
      _ -> nil
    end
  end

  defp extract_provided_key(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _] -> String.trim(token)
      ["bearer " <> token | _] -> String.trim(token)
      _ -> conn |> get_req_header("x-api-key") |> List.first()
    end
  end

  defp valid_key?(provided, expected) when is_binary(provided) and is_binary(expected) do
    Plug.Crypto.secure_compare(provided, expected)
  end

  defp valid_key?(_, _), do: false
end

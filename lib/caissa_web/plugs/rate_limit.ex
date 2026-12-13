defmodule CaissaWeb.Plugs.RateLimit do
  @moduledoc """
  Plug enforcing per-IP rate limits on API endpoints using `CaissaWeb.RateLimiter`.

  Supports `fly-client-ip` (Fly.io) and `x-forwarded-for` headers, falling back
  to `conn.remote_ip`.

  ## Options
    * `:scope` - Atom identifying the bucket scope (default: `:api`)
    * `:limit` - Max requests per window (overridable via `:caissa, :api_rate_limit`)
    * `:window_ms` - Window duration in milliseconds (default: 60_000)
  """

  import Plug.Conn

  alias CaissaWeb.RateLimiter

  @behaviour Plug

  @default_limit 60
  @default_window_ms :timer.minutes(1)

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, opts) do
    scope = Keyword.get(opts, :scope, :api)
    config = Application.get_env(:caissa, :api_rate_limit) || []
    limit = Keyword.get(config, :limit, Keyword.get(opts, :limit, @default_limit))
    window_ms = Keyword.get(config, :window_ms, Keyword.get(opts, :window_ms, @default_window_ms))

    if limit == :infinity do
      conn
    else
      client_ip = extract_client_ip(conn)

      case RateLimiter.check_rate(scope, client_ip, limit, window_ms) do
        {:allow, _count} ->
          conn

        {:deny, retry_after} ->
          conn
          |> put_resp_header("retry-after", Integer.to_string(retry_after))
          |> put_resp_content_type("application/json")
          |> send_resp(
            :too_many_requests,
            Jason.encode!(%{error: "rate_limit_exceeded", retry_after: retry_after})
          )
          |> halt()
      end
    end
  end

  defp extract_client_ip(conn) do
    cond do
      fly_ip = first_header(conn, "fly-client-ip") ->
        fly_ip

      forwarded = first_header(conn, "x-forwarded-for") ->
        forwarded |> String.split(",") |> List.first() |> String.trim()

      true ->
        conn.remote_ip |> :inet.ntoa() |> List.to_string()
    end
  end

  defp first_header(conn, name) do
    case get_req_header(conn, name) do
      [val | _] when is_binary(val) and val != "" -> String.trim(val)
      _ -> nil
    end
  end
end

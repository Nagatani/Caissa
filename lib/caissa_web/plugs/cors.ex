defmodule CaissaWeb.Plugs.CORS do
  @moduledoc """
  Lightweight CORS plug for external frontend access to Caissa's JSON API.

  Configure allowed origins via:

      config :caissa, :cors_origins, ["https://example.com"]

  Defaults to `"*"` so local HTML/JS pages and separate dev servers can connect
  out of the box.
  """

  import Plug.Conn

  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    origin = resolve_origin(conn)

    conn =
      conn
      |> maybe_put_origin(origin)
      |> put_resp_header("access-control-allow-methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
      |> put_resp_header("access-control-allow-headers", "content-type, authorization, accept")
      |> put_resp_header("access-control-max-age", "3600")

    if conn.method == "OPTIONS" do
      conn
      |> send_resp(:no_content, "")
      |> halt()
    else
      conn
    end
  end

  defp resolve_origin(conn) do
    case Application.get_env(:caissa, :cors_origins, "*") do
      "*" ->
        "*"

      origins when is_list(origins) ->
        req_origin = conn |> get_req_header("origin") |> List.first()
        if req_origin in origins, do: req_origin, else: nil

      origin when is_binary(origin) ->
        origin
    end
  end

  defp maybe_put_origin(conn, nil), do: conn

  defp maybe_put_origin(conn, origin) do
    conn
    |> put_resp_header("access-control-allow-origin", origin)
    |> put_resp_header("vary", "origin")
  end
end

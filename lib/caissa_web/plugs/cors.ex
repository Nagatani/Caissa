defmodule CaissaWeb.Plugs.CORS do
  @moduledoc """
  Origin-enforcing CORS plug for Caissa's JSON API.

  Uses `CaissaWeb.OriginPolicy` to validate the `Origin` header:

    * Same-origin or whitelisted origins receive `Access-Control-Allow-Origin`
      and pass through (with `OPTIONS` preflight returning `204 No Content`).
    * Disallowed origins are rejected immediately with `403 Forbidden` and
      `{"error": "origin_not_allowed"}`.
    * Requests without an `Origin` header (e.g., same-origin `GET` or direct
      server calls) pass through without emitting wildcard CORS headers.
  """

  import Plug.Conn

  alias CaissaWeb.OriginPolicy

  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case get_req_header(conn, "origin") do
      [origin | _] ->
        handle_origin_request(conn, origin)

      [] ->
        if conn.method == "OPTIONS" do
          conn
          |> put_cors_method_headers()
          |> send_resp(:no_content, "")
          |> halt()
        else
          conn
        end
    end
  end

  defp handle_origin_request(conn, origin) do
    if OriginPolicy.allowed_conn_origin?(conn, origin) do
      conn =
        conn
        |> put_resp_header("access-control-allow-origin", origin)
        |> put_resp_header("vary", "origin")
        |> put_cors_method_headers()

      if conn.method == "OPTIONS" do
        conn
        |> send_resp(:no_content, "")
        |> halt()
      else
        conn
      end
    else
      conn
      |> put_resp_content_type("application/json")
      |> send_resp(:forbidden, Jason.encode!(%{error: "origin_not_allowed"}))
      |> halt()
    end
  end

  defp put_cors_method_headers(conn) do
    conn
    |> put_resp_header("access-control-allow-methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
    |> put_resp_header(
      "access-control-allow-headers",
      "content-type, authorization, x-api-key, accept"
    )
    |> put_resp_header("access-control-max-age", "3600")
  end
end

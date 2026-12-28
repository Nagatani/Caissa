defmodule CaissaWeb.ClientIP do
  @moduledoc """
  Resolves the client IP once per request, for every entry point.

  Sockets are dispatched before the endpoint's plugs and can only read `x-` headers,
  so `CaissaWeb.Endpoint.caissa_socket/1` stores the result in an internal request
  header. Any value a client sends under that name is discarded.

  Proxy headers are ignored unless `:caissa, :client_ip_header` names the one your proxy
  sets. On Fly.io this is automatic. For comma-separated headers such as
  `x-forwarded-for`, only the last entry is used, because earlier entries can be
  supplied by the client.
  """

  import Plug.Conn

  @header "x-caissa-client-ip"
  @unknown "unknown"

  @doc "Resolves the client IP and stores it on the connection."
  @spec put(Plug.Conn.t()) :: Plug.Conn.t()
  def put(conn) do
    conn
    |> delete_req_header(@header)
    |> put_req_header(@header, resolve(conn))
  end

  @doc "Returns the client key of a request."
  @spec resolve(Plug.Conn.t()) :: String.t()
  def resolve(conn), do: to_key(from_trusted_header(conn) || conn.remote_ip)

  @doc "Returns the client key stored by `put/1` from the `x-` headers of a socket."
  @spec get([{String.t(), String.t()}] | nil) :: String.t()
  def get(headers) when is_list(headers) do
    case List.keyfind(headers, @header, 0) do
      {_, key} -> key
      nil -> @unknown
    end
  end

  def get(nil), do: @unknown

  defp from_trusted_header(conn) do
    with name when is_binary(name) <- trusted_header(),
         [_ | _] = values <- get_req_header(conn, name),
         last = values |> List.last() |> String.split(",") |> List.last() |> String.trim(),
         {:ok, ip} <- :inet.parse_strict_address(String.to_charlist(last)) do
      ip
    else
      _ -> nil
    end
  end

  # Fly.io always sets this header itself
  defp trusted_header do
    Application.get_env(:caissa, :client_ip_header) ||
      if(System.get_env("FLY_APP_NAME"), do: "fly-client-ip")
  end

  # IPv4-mapped IPv6 address
  defp to_key({0, 0, 0, 0, 0, 0xFFFF, ab, cd}) do
    to_key({div(ab, 256), rem(ab, 256), div(cd, 256), rem(cd, 256)})
  end

  # One IPv6 subscriber normally controls a whole /64
  defp to_key({a, b, c, d, _, _, _, _}) do
    "#{:inet.ntoa({a, b, c, d, 0, 0, 0, 0})}/64"
  end

  defp to_key(ip), do: ip |> :inet.ntoa() |> List.to_string()
end

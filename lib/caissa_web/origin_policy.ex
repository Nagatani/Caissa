defmodule CaissaWeb.OriginPolicy do
  @moduledoc """
  Centralized origin allowlist policy shared by both the HTTP JSON API
  (`CaissaWeb.Plugs.CORS`) and the WebSocket endpoint (`CaissaWeb.UserSocket`).

  ## Configuration

  Configured via `:caissa, :allowed_origins`:

    * `[]` (default in prod/test) - **Same-origin only** (matches `CaissaWeb.Endpoint`).
    * `["https://play.example.com", "https://*.example.com"]` - Same-origin plus
      explicitly whitelisted origins or wildcard subdomains.
    * `:any` - Allow any origin (intended for local `dev` convenience only).

  In `config/runtime.exs`, `CAISSA_ALLOWED_ORIGINS` (comma-separated) can be set
  at deploy time without recompiling.
  """

  @doc """
  Parses a comma-separated `CAISSA_ALLOWED_ORIGINS` environment variable string.
  """
  @spec parse_env(String.t() | nil) :: :any | [String.t()] | nil
  def parse_env(nil), do: nil

  def parse_env(raw) when is_binary(raw) do
    entries =
      raw
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    cond do
      entries == [] -> nil
      "*" in entries -> :any
      true -> entries
    end
  end

  @doc """
  Returns the currently configured `:allowed_origins` policy.
  Defaults to `[]` (strict same-origin only).
  """
  @spec allowed_origins() :: :any | [String.t()]
  def allowed_origins do
    Application.get_env(:caissa, :allowed_origins, [])
  end

  @doc """
  Phoenix Socket `check_origin` MFA callback.

  Wired in `CaissaWeb.Endpoint` as:

      websocket: [check_origin: {CaissaWeb.OriginPolicy, :check_socket_origin?, []}]
  """
  @spec check_socket_origin?(URI.t()) :: boolean()
  def check_socket_origin?(%URI{} = origin_uri) do
    allowed_uri?(origin_uri, [endpoint_uri()])
  end

  @doc """
  Checks whether an HTTP request's `Origin` header is allowed for `conn`.
  """
  @spec allowed_conn_origin?(Plug.Conn.t(), String.t()) :: boolean()
  def allowed_conn_origin?(%Plug.Conn{} = conn, origin) when is_binary(origin) do
    case allowed_origins() do
      :any ->
        true

      _ ->
        case parse_origin(origin) do
          {:ok, origin_uri} ->
            allowed_uri?(origin_uri, [conn_uri(conn), endpoint_uri()])

          :error ->
            false
        end
    end
  end

  @doc """
  Checks whether a parsed `%URI{}` is allowed by the current policy or matches
  any of the `same_origin_uris`.
  """
  @spec allowed_uri?(URI.t(), [URI.t()]) :: boolean()
  def allowed_uri?(%URI{} = origin_uri, same_origin_uris \\ []) do
    case allowed_origins() do
      :any ->
        true

      list when is_list(list) ->
        Enum.any?(same_origin_uris, &uri_matches_exact?(origin_uri, &1)) or
          Enum.any?(list, &matches_rule?(origin_uri, &1))

      _ ->
        Enum.any?(same_origin_uris, &uri_matches_exact?(origin_uri, &1))
    end
  end

  # Private helpers

  defp endpoint_uri do
    CaissaWeb.Endpoint.struct_url()
  end

  defp conn_uri(%Plug.Conn{} = conn) do
    %URI{
      scheme: Atom.to_string(conn.scheme),
      host: conn.host,
      port: conn.port
    }
  end

  defp parse_origin("null"), do: :error

  defp parse_origin(origin) when is_binary(origin) do
    uri = URI.parse(origin)

    if is_binary(uri.scheme) and uri.scheme in ["http", "https"] and
         is_binary(uri.host) and uri.host != "" do
      {:ok, uri}
    else
      :error
    end
  end

  defp matches_rule?(_origin_uri, "*"), do: true

  defp matches_rule?(origin_uri, rule) when is_binary(rule) do
    trimmed = String.trim(rule)

    cond do
      String.contains?(trimmed, "://") ->
        match_full_origin_rule?(origin_uri, trimmed)

      String.starts_with?(trimmed, "*.") ->
        match_wildcard_host?(origin_uri.host, String.downcase(trimmed))

      trimmed != "" ->
        downcase(origin_uri.host) == String.downcase(trimmed)

      true ->
        false
    end
  end

  defp matches_rule?(_origin_uri, _rule), do: false

  defp match_full_origin_rule?(origin_uri, rule) do
    case String.split(rule, "://", parts: 2) do
      [scheme, rest] ->
        if downcase(origin_uri.scheme) == String.downcase(scheme) do
          {rule_host, rule_port} = split_host_port(rest, scheme)

          port_matches? =
            normalize_port(origin_uri.scheme, origin_uri.port) ==
              normalize_port(scheme, rule_port)

          host_matches? =
            if String.starts_with?(rule_host, "*.") do
              match_wildcard_host?(origin_uri.host, String.downcase(rule_host))
            else
              downcase(origin_uri.host) == String.downcase(rule_host)
            end

          port_matches? and host_matches?
        else
          false
        end

      _ ->
        false
    end
  end

  defp split_host_port(rest, scheme) do
    authority = rest |> String.split("/", parts: 2) |> List.first()

    case String.split(authority, ":", parts: 2) do
      [host, port_str] ->
        case Integer.parse(port_str) do
          {port, ""} -> {host, port}
          _ -> {authority, default_port(scheme)}
        end

      [host] ->
        {host, default_port(scheme)}
    end
  end

  defp match_wildcard_host?(host, "*." <> suffix) when is_binary(host) and suffix != "" do
    host_down = String.downcase(host)
    String.ends_with?(host_down, "." <> suffix) and byte_size(host_down) > byte_size(suffix) + 1
  end

  defp match_wildcard_host?(_, _), do: false

  defp uri_matches_exact?(%URI{} = a, %URI{} = b) do
    is_binary(a.host) and is_binary(b.host) and
      downcase(a.scheme) == downcase(b.scheme) and
      downcase(a.host) == downcase(b.host) and
      normalize_port(a.scheme, a.port) == normalize_port(b.scheme, b.port)
  end

  defp normalize_port(scheme, nil), do: default_port(scheme)
  defp normalize_port(_scheme, port) when is_integer(port), do: port

  defp default_port("http"), do: 80
  defp default_port("https"), do: 443
  defp default_port("ws"), do: 80
  defp default_port("wss"), do: 443
  defp default_port(_), do: nil

  defp downcase(nil), do: nil
  defp downcase(str) when is_binary(str), do: String.downcase(str)
end

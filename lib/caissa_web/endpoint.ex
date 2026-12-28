defmodule CaissaWeb.Endpoint do
  @moduledoc """
  The WebSocket for external clients, to add to the endpoint of your app:

      use Phoenix.Endpoint, otp_app: :my_app
      import CaissaWeb.Endpoint

      caissa_socket "/socket"

  Not needed for players who use the LiveView pages.
  """

  @doc """
  Adds the socket at `path`. Origins are checked by `CaissaWeb.OriginPolicy`.
  """
  defmacro caissa_socket(path) do
    quote do
      # Sockets are dispatched before plugs run, so the client IP is resolved here
      def call(conn, opts), do: conn |> CaissaWeb.ClientIP.put() |> super(opts)

      socket unquote(path), CaissaWeb.UserSocket,
        websocket: [
          check_origin: {CaissaWeb.OriginPolicy, :check_socket_origin?, [__MODULE__]},
          connect_info: [:x_headers]
        ],
        longpoll: false
    end
  end
end

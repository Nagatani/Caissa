defmodule CaissaWeb.TestEndpoint do
  @moduledoc "Stands in for the endpoint of an app that uses Caissa."

  use Phoenix.Endpoint, otp_app: :caissa
  import CaissaWeb.Endpoint

  @session_options [store: :cookie, key: "_test_key", signing_salt: "test"]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  caissa_socket "/socket"

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Jason

  plug Plug.Session, @session_options
  plug CaissaWeb.TestRouter
end

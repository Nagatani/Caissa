defmodule CaissaWeb.Mount do
  @moduledoc false
  # Tells the LiveViews where and how the app mounted them (see CaissaWeb.Router), as
  # `@caissa`

  import Phoenix.Component, only: [assign: 2]

  alias CaissaWeb.ClientIP

  def live_session_options(base, opts) do
    opts = Keyword.validate!(opts, [:title, :layout, as: :caissa, on_mount: []])

    caissa = %{
      base: String.trim_trailing(base, "/"),
      title: opts[:title],
      layout?: opts[:layout] != nil
    }

    session_opts = [
      session: {__MODULE__, :session, []},
      on_mount: [{__MODULE__, caissa} | List.wrap(opts[:on_mount])]
    ]

    {opts[:as], session_opts ++ Keyword.take(opts, [:layout])}
  end

  # The session is signed, so clients cannot change the IP address
  def session(conn), do: %{"caissa_client_ip" => ClientIP.resolve(conn)}

  def on_mount(caissa, _params, session, socket) do
    {:cont, assign(socket, caissa: caissa, client_ip: session["caissa_client_ip"])}
  end

  def lobby_path(%{base: ""}), do: "/"
  def lobby_path(%{base: base}), do: base

  def room_path(%{base: base}, room_id, query \\ %{}) do
    path = "#{base}/rooms/#{URI.encode(room_id, &URI.char_unreserved?/1)}"
    if query == %{}, do: path, else: path <> "?" <> URI.encode_query(query)
  end
end

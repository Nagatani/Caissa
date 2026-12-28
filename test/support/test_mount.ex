defmodule CaissaWeb.TestMount do
  @moduledoc "Turns away visitors with ?banned, like an app requiring a login."

  import Phoenix.LiveView

  def on_mount(:default, %{"banned" => _}, _session, socket) do
    {:halt, redirect(socket, to: "/login")}
  end

  def on_mount(:default, _params, _session, socket), do: {:cont, socket}
end

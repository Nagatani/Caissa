defmodule Caissa.Application do
  @moduledoc false
  # Runs the rooms. Pages and sockets are served by the endpoint of the app using Caissa

  use Application

  @impl true
  def start(_type, _args) do
    Caissa.Games.validate!()

    children = [
      {Phoenix.PubSub, name: Caissa.PubSub},
      CaissaWeb.RateLimiter,
      Caissa.Room.Registry,
      Caissa.Room.OwnerRegistry,
      {DynamicSupervisor, name: Caissa.Room.BotSupervisor},
      Caissa.Room.Supervisor
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Caissa.Supervisor]

    with {:ok, pid} <- Supervisor.start_link(children, opts) do
      # Before the endpoint starts, so returning players find their room
      Caissa.Room.Store.restore_all()
      {:ok, pid}
    end
  end
end

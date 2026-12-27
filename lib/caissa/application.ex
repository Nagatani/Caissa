defmodule Caissa.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    Caissa.Games.validate!()

    children = [
      CaissaWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:caissa, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Caissa.PubSub},
      CaissaWeb.RateLimiter,
      Caissa.Room.Registry,
      Caissa.Room.OwnerRegistry,
      {DynamicSupervisor, name: Caissa.Room.BotSupervisor},
      Caissa.Room.Supervisor,
      # Start to serve requests, typically the last entry
      CaissaWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Caissa.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    CaissaWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end

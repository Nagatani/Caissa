defmodule CaissaServer.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      CaissaServer.Telemetry,
      {DNSCluster, query: Application.get_env(:caissa_server, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: CaissaServer.PubSub},
      CaissaServer.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: CaissaServer.Supervisor)
  end

  # Tell Phoenix to update the endpoint configuration whenever the application is updated
  @impl true
  def config_change(changed, _new, removed) do
    CaissaServer.Endpoint.config_change(changed, removed)
    :ok
  end
end

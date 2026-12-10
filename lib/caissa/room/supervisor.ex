defmodule Caissa.Room.Supervisor do
  @moduledoc """
  `DynamicSupervisor` responsible for spawning and supervising `Caissa.Room.Server` processes.
  """

  use DynamicSupervisor

  alias Caissa.Room.Server

  def start_link(init_arg \\ []) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  @doc """
  Starts a new `Caissa.Room.Server` child process under this supervisor.
  """
  @spec start_room(keyword()) :: DynamicSupervisor.on_start_child()
  def start_room(opts) when is_list(opts) do
    DynamicSupervisor.start_child(__MODULE__, {Server, opts})
  end

  @doc """
  Terminates a running room process by PID.
  """
  @spec stop_room(pid()) :: :ok | {:error, :not_found}
  def stop_room(pid) when is_pid(pid) do
    DynamicSupervisor.terminate_child(__MODULE__, pid)
  end

  @doc """
  Returns the count of active room processes under supervision.
  """
  @spec count_rooms() :: non_neg_integer()
  def count_rooms do
    %{active: active} = DynamicSupervisor.count_children(__MODULE__)
    active
  end
end

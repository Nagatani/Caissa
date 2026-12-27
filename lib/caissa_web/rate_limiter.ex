defmodule CaissaWeb.RateLimiter do
  @moduledoc """
  Lightweight ETS-backed fixed-window rate limiter with periodic table cleanup.

  Avoids external dependencies while providing atomic, lock-free request counting
  across concurrent BEAM processes.
  """

  use GenServer

  @table __MODULE__
  @cleanup_interval_ms :timer.minutes(5)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Records a hit for `{scope, key}` within a fixed window of `window_ms` milliseconds.

  Returns `{:allow, count}` if under or equal to `limit`, or `{:deny, retry_after_sec}`
  if the limit has been exceeded.
  """
  @spec check_rate(atom(), String.t(), pos_integer(), pos_integer()) ::
          {:allow, pos_integer()} | {:deny, pos_integer()}
  def check_rate(scope, key, limit, window_ms)
      when is_atom(scope) and is_binary(key) and is_integer(limit) and limit > 0 and
             is_integer(window_ms) and window_ms > 0 do
    now_ms = System.system_time(:millisecond)
    bucket = div(now_ms, window_ms)
    ets_key = {scope, key, bucket}

    count =
      :ets.update_counter(
        @table,
        ets_key,
        {2, 1},
        {ets_key, 0, bucket * window_ms + window_ms}
      )

    if count <= limit do
      {:allow, count}
    else
      remaining_ms = max(1, (bucket + 1) * window_ms - now_ms)
      {:deny, ceil(remaining_ms / 1000)}
    end
  end

  @doc """
  Returns whether `limit` hits were already recorded in the current window, without
  recording a new one.
  """
  @spec exceeded?(atom(), String.t(), pos_integer(), pos_integer()) :: boolean()
  def exceeded?(scope, key, limit, window_ms) do
    bucket = div(System.system_time(:millisecond), window_ms)

    case :ets.lookup(@table, {scope, key, bucket}) do
      [{_key, count, _expires_at}] -> count >= limit
      [] -> false
    end
  end

  @doc """
  Clears all rate-limit buckets (useful in tests).
  """
  @spec reset() :: :ok
  def reset do
    :ets.delete_all_objects(@table)
    :ok
  end

  # GenServer Callbacks

  @impl true
  def init(_opts) do
    :ets.new(@table, [
      :named_table,
      :public,
      :set,
      read_concurrency: true,
      write_concurrency: true
    ])

    schedule_cleanup()
    {:ok, %{}}
  end

  @impl true
  def handle_info(:cleanup, state) do
    now_ms = System.system_time(:millisecond)
    # Delete entries whose window expiration (element 3) is in the past
    :ets.select_delete(@table, [{{:_, :_, :"$1"}, [{:<, :"$1", now_ms}], [true]}])
    schedule_cleanup()
    {:noreply, state}
  end

  defp schedule_cleanup do
    Process.send_after(self(), :cleanup, @cleanup_interval_ms)
  end
end

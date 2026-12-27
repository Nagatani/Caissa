defmodule Caissa.Game.Helpers do
  @moduledoc """
  Small building blocks shared by game modules.
  """

  @type player_id :: Caissa.Game.Behaviour.player_id()

  @doc """
  Returns the player IDs, in join order, from the options given to `init_state/1`.
  """
  @spec player_ids(map()) :: [player_id()]
  def player_ids(options) do
    options
    |> Map.get(:players, [])
    |> Enum.map(fn
      %{id: id} -> id
      id when is_binary(id) -> id
    end)
  end

  @doc """
  Returns the player after `player_id` in turn order, wrapping around at the end.

      iex> Caissa.Game.Helpers.next_player(["a", "b", "c"], "c")
      "a"
  """
  @spec next_player([player_id(), ...], player_id()) :: player_id()
  def next_player(order, player_id) do
    index = Enum.find_index(order, &(&1 == player_id))
    Enum.at(order, rem(index + 1, length(order)))
  end

  @doc """
  Builds a `{:finished, %{rankings: rankings}}` status, highest score first.

  Players with equal scores share a rank. `left` lists players who left during the match,
  most recent first; they rank below everyone else, the earliest last.

      iex> Caissa.Game.Helpers.rank_by_score(["a", "b", "c"], %{"a" => 1, "b" => 3, "c" => 1}, ["d"])
      {:finished, %{rankings: [["b"], ["a", "c"], ["d"]]}}
  """
  @spec rank_by_score([player_id()], %{player_id() => number()}, [player_id()]) ::
          {:finished, %{rankings: [[player_id()]]}}
  def rank_by_score(player_ids, scores, left \\ []) do
    ranked =
      player_ids
      |> Enum.group_by(&Map.fetch!(scores, &1))
      |> Enum.sort(:desc)
      |> Enum.map(fn {_score, ids} -> ids end)

    {:finished, %{rankings: ranked ++ Enum.map(left, &[&1])}}
  end
end

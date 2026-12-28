defmodule CaissaWeb.GamePresentation do
  @moduledoc """
  Finds and renders what a game provides for LiveView through `CaissaWeb.GameBoard`, with
  defaults for anything it leaves out.
  """

  use Phoenix.Component

  alias Caissa.Games

  attr :room, :map, required: true
  attr :player_id, :string, default: nil
  attr :can_act?, :boolean, required: true
  attr :ui, :map, required: true

  def board(assigns) do
    assigns = assign(assigns, :board, board_module(assigns.room.game_module))

    ~H"""
    <%= cond do %>
      <% is_nil(@board) -> %>
        <.notice id="unsupported-board-fallback">
          このゲームの LiveView 専用盤面はまだ実装されていません（外部フロントエンド / WebSocket API からは利用できます）。
        </.notice>
      <% is_nil(@room.game_state) -> %>
        <.notice id="board-waiting">{@room.game_metadata.description}</.notice>
      <% true -> %>
        <div class="caissa-board" data-caissa-game={@room.game_metadata.id}>
          {@board.board(%{
            __changed__: nil,
            room: @room,
            game: @room.game_state,
            player_id: @player_id,
            can_act?: @can_act?,
            ui: @ui
          })}
        </div>
    <% end %>
    """
  end

  attr :id, :string, required: true
  slot :inner_block, required: true

  defp notice(assigns) do
    ~H"""
    <p id={@id} class="caissa-notice">{render_slot(@inner_block)}</p>
    """
  end

  @type seat :: %{symbol: String.t(), class: String.t(), label: String.t()}

  @doc "Returns the presentation of the seat at `index` (0-based)."
  @spec seat(module(), non_neg_integer()) :: seat()
  def seat(game_module, index) do
    case game_module |> optional(:seats, []) |> Enum.at(index) do
      {symbol, class, label} ->
        %{symbol: symbol, class: class, label: label}

      nil ->
        %{
          symbol: "#{index + 1}",
          class: "caissa-neutral",
          label: "Player #{index + 1}"
        }
    end
  end

  @doc "Returns the CSS of the board, or nil."
  @spec css(module()) :: String.t() | nil
  def css(game_module), do: optional(game_module, :__css__, nil)

  @doc "Translates an error reason from the room or a game into a message."
  @spec error_message(module(), atom() | String.t()) :: String.t()
  def error_message(_game_module, reason) when is_binary(reason), do: reason

  def error_message(game_module, reason) do
    Map.get(optional(game_module, :error_messages, %{}), reason) || common_message(reason)
  end

  # `MyGames.TreasureHunt` is shown by `MyGames.TreasureHunt.Board`
  defp board_module(game_module) do
    module = Module.concat(game_module, Board)
    if Games.implements?(module, :board, 1), do: module
  end

  defp optional(game_module, function, default) do
    module = Module.concat(game_module, Board)
    if Games.implements?(module, function, 0), do: apply(module, function, []), else: default
  end

  defp common_message(:not_your_turn), do: "あなたの番ではありません。しばらくお待ちください。"
  defp common_message(:illegal_move), do: "そこには置けません。"
  defp common_message(:game_not_started), do: "対局が始まるまでお待ちください。"
  defp common_message(:game_already_finished), do: "この対局はすでに終了しています。"
  defp common_message(:game_not_finished), do: "対局中はリセットできません。"
  defp common_message(:game_already_started), do: "対局はすでに始まっています。"
  defp common_message(:not_enough_players), do: "人数が揃っていません。招待URLから参加を待ってください。"
  defp common_message(:not_host), do: "この操作ができるのはホストだけです。"
  defp common_message(:room_full), do: "席が埋まっています。"
  defp common_message(:game_in_progress), do: "対局中は変更できません。"
  defp common_message(:bots_not_supported), do: "このゲームではボットを使えません。"
  defp common_message(:not_a_player), do: "観戦中は操作できません。"
  defp common_message(:game_error), do: "ゲームの処理中に問題が起きました。盤面は変わっていません。"
  defp common_message(_reason), do: "操作を完了できませんでした。"
end

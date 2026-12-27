defmodule CaissaWeb.GamePresentation do
  @moduledoc """
  How each game's seats and errors are shown in LiveView.

  A new game only needs `seats/1` and, for its board, a component in
  `CaissaWeb.GameBoards`. Seats are listed in join order. Each one combines a symbol with
  a colour, so players can be told apart without relying on colour alone.
  """

  alias Caissa.Games.{Chess, ColorReversi, ConnectFour, Reversi, TicTacToe}

  @type seat :: %{symbol: String.t(), class: String.t(), label: String.t()}

  @doc "Returns the presentation of the seat at `index` (0-based)."
  @spec seat(module(), non_neg_integer()) :: seat()
  def seat(game_module, index) do
    case Enum.at(seats(game_module), index) do
      {symbol, class, label} -> %{symbol: symbol, class: class, label: label}
      nil -> default_seat(index)
    end
  end

  defp default_seat(index) do
    %{
      symbol: "#{index + 1}",
      class: "bg-slate-200 text-slate-700 dark:bg-slate-800 dark:text-slate-200",
      label: "Player #{index + 1}"
    }
  end

  defp seats(TicTacToe) do
    [
      {"×", "bg-indigo-500/15 text-indigo-600 dark:text-indigo-400", "先攻 (×)"},
      {"○", "bg-rose-500/15 text-rose-500 dark:text-rose-400", "後攻 (○)"}
    ]
  end

  defp seats(Chess) do
    [
      {"♔", "bg-stone-200 text-slate-900 dark:bg-slate-200 dark:text-slate-900", "先攻 (白)"},
      {"♚", "bg-slate-800 text-white dark:bg-slate-950 dark:text-white", "後攻 (黒)"}
    ]
  end

  defp seats(Reversi) do
    [
      {"●", "bg-slate-900 text-white", "先攻 (黒)"},
      {"○", "bg-white text-slate-900 border border-slate-300", "後攻 (白)"}
    ]
  end

  defp seats(ConnectFour) do
    [
      {"●", "bg-rose-500 text-white", "先攻 (赤)"},
      {"●", "bg-amber-400 text-slate-900", "後攻 (黄)"}
    ]
  end

  defp seats(ColorReversi) do
    [
      {"●", "bg-rose-600 text-white", "赤"},
      {"▲", "bg-blue-600 text-white", "青"},
      {"■", "bg-emerald-600 text-white", "緑"},
      {"◆", "bg-amber-400 text-slate-900", "黄"}
    ]
  end

  defp seats(_game_module), do: []

  @doc "Translates an error reason from the room or a game into a message."
  @spec error_message(atom() | String.t()) :: String.t()
  def error_message(reason) when is_binary(reason), do: reason
  def error_message(:not_your_turn), do: "あなたの番ではありません。しばらくお待ちください。"
  def error_message(:cell_already_taken), do: "そのマスにはすでに駒が置かれています。"
  def error_message(:illegal_move), do: "そこには置けません。"
  def error_message(:already_picked), do: "この回の数字はもう選んでいます。"
  def error_message(:round_closed), do: "この回の受付は終わりました。"
  def error_message(:invalid_promotion), do: "その駒には昇格できません。"
  def error_message(:column_full), do: "その列はいっぱいです。別の列を選んでください。"
  def error_message(:game_not_started), do: "対局が始まるまでお待ちください。"
  def error_message(:game_already_finished), do: "この対局はすでに終了しています。"
  def error_message(:game_not_finished), do: "対局中はリセットできません。"
  def error_message(:game_already_started), do: "対局はすでに始まっています。"
  def error_message(:not_enough_players), do: "人数が揃っていません。招待URLから参加を待ってください。"
  def error_message(:not_host), do: "この操作ができるのはホストだけです。"
  def error_message(:room_full), do: "席が埋まっています。"
  def error_message(:game_in_progress), do: "対局中は変更できません。"
  def error_message(:bots_not_supported), do: "このゲームではボットを使えません。"
  def error_message(:not_a_player), do: "観戦中は操作できません。"
  def error_message(:game_error), do: "ゲームの処理中に問題が起きました。盤面は変わっていません。"
  def error_message(_reason), do: "操作を完了できませんでした。"
end

defmodule Caissa.Games.ConnectFour do
  @moduledoc """
  Connect Four（四目並べ / 7列×6段）の `Caissa.Game.Behaviour` 実装サンプル。

  ## Caissa サーバーへの組み込み手順

  1. このファイルを Caissa 本体の `lib/caissa/games/connect_four.ex` へ配置します。
  2. `lib/caissa/games.ex` の `@games` リストに `Caissa.Games.ConnectFour` を追加します。
     ```elixir
     @games [
       Caissa.Games.TicTacToe,
       Caissa.Games.Reversi,
       Caissa.Games.Chess,
       Caissa.Games.ConnectFour
     ]
     ```
  3. サーバーを再起動すると、以下の外部 API へ自動的に対応します：
     - `GET /api/games` に `id: "connect_four"` が返却される
     - `POST /api/rooms` および WebSocket `"lobby"` の `"create_room"` で
       `{"game_id": "connect_four"}` のルームが作成できる
     - WebSocket `"room:<room_id>"` の `"action"` イベントで
       `{"type": "drop", "column": 3}`（`0..6`）を受け付け、
       更新後の盤面を `"room_updated"` として全参加者・観戦者へブロードキャストする

  ## ルール・内部表現

  - 先攻（1人目）は `:red`、後攻（2人目）は `:yellow`。
  - 盤面は 6段（`row = 0..5`、上が 0・下が 5）× 7列（`col = 0..6`、左が 0・右が 6）。
  - 内部状態では `0..41`（`row * 7 + col`）をキーとするマップで保持し、
    外部 API 返却時は `serialize_state/1` で 42 要素の JSON 配列へ変換します。
  """

  @behaviour Caissa.Game.Behaviour

  @rows 6
  @cols 7
  @total_cells @rows * @cols
  @directions [{0, 1}, {1, 0}, {1, 1}, {1, -1}]

  @type mark :: :red | :yellow
  @type column :: 0..6
  @type position :: 0..41

  @doc """
  ゲームのメタデータを返します。

  - `id`: REST API (`POST /api/rooms`) や WebSocket (`lobby` の `create_room`) で
    指定する一意の識別子 (`"connect_four"`)。
  - `name` / `description`: `GET /api/games` やルームスナップショットの
    `game_name` / `game_description` にそのまま出力されます。
  """
  @impl true
  def metadata do
    %{
      id: "connect_four",
      name: "Connect Four (四目並べ)",
      description: "7列×6段の盤面にディスクを落とし、縦・横・斜めに4つ揃える対戦ゲーム"
    }
  end

  @doc """
  対局に必要なプレイヤー人数を返します（2人固定）。

  `Caissa.Room.Server` はこの値をもとに以下を自動制御します：
  - 2人目が `room:<room_id>` に参加した瞬間に `init_state/1` を呼んで `status: "playing"` へ遷移
  - 3人目以降の参加者は自動的に `role_mode: "spectator"`（観戦モード）として入室
  """
  @impl true
  def valid_players_count, do: 2..2

  @doc """
  対局開始時（2人目の参加時）および再戦時（`"reset"` イベント受信時）に
  `Caissa.Room.Server` から呼ばれます。

  返却マップに `marks_by_player: %{player_id => role_atom}` を含めておくと、
  `Caissa.Room.Server` が各プレイヤーの `role` フィールド（`"red"` / `"yellow"`）を
  自動的に更新してくれます。
  """
  @impl true
  def init_state(options \\ %{}) do
    player_ids = extract_player_ids(Map.get(options, :players, []))
    p1 = Enum.at(player_ids, 0)
    p2 = Enum.at(player_ids, 1)

    marks_by_player =
      [{p1, :red}, {p2, :yellow}]
      |> Enum.reject(fn {id, _mark} -> is_nil(id) end)
      |> Map.new()

    board = Map.new(0..(@total_cells - 1), fn pos -> {pos, nil} end)

    %{
      rows: @rows,
      cols: @cols,
      board: board,
      players: %{red: p1, yellow: p2},
      marks_by_player: marks_by_player,
      current_turn: p1,
      current_mark: :red,
      move_count: 0,
      last_move: nil,
      winning_line: nil,
      winner: nil
    }
  end

  @doc """
  プレイヤーからのアクションを検証し、新しいゲーム状態を返す純粋関数です。

  クライアントが `room:<room_id>` へ `"action"` を送信すると、
  `parse_action/1` で変換された `action`（例: `{:drop, 3}`）がここへ渡されます。

  - 成功時 `{:ok, new_state}`: `Room.Server` が `check_status/1` で勝敗判定し、
    全クライアントへ `"room_updated"` をプッシュします。
  - 失敗時 `{:error, reason}`: 送信元クライアントへ `phx_reply` のエラー応答
    `{"reason": "<reason文字列>"}` として返却されます（例: `"not_your_turn"`,
    `"column_full"`, `"invalid_column"`, `"game_already_finished"`）。
  """
  @impl true
  def handle_action(state, player_id, action) do
    with :ok <- ensure_game_ongoing(state),
         {:ok, mark} <- fetch_player_mark(state, player_id),
         :ok <- ensure_players_turn(state, player_id),
         {:ok, col} <- parse_column(action),
         {:ok, row} <- find_landing_row(state.board, col) do
      index = row * @cols + col
      new_board = Map.put(state.board, index, mark)
      new_move_count = state.move_count + 1
      winning_line = find_winning_line(new_board, row, col, mark)
      winner = if winning_line, do: player_id, else: nil

      {next_mark, next_turn} =
        if winner != nil or new_move_count >= @total_cells do
          {state.current_mark, nil}
        else
          nm = opposite_mark(mark)
          {nm, Map.get(state.players, nm)}
        end

      new_state = %{
        state
        | board: new_board,
          current_mark: next_mark,
          current_turn: next_turn,
          move_count: new_move_count,
          last_move: %{row: row, col: col, index: index},
          winning_line: winning_line,
          winner: winner
      }

      {:ok, new_state}
    end
  end

  @doc """
  現在の勝敗状態を返します。`CaissaWeb.RoomSerializer` により以下のように JSON 化されます：

  - `:ongoing` -> `room.status = "playing"`, `room.game_result = {"type": "ongoing"}`
  - `{:winner, id}` -> `room.status = "finished"`, `room.game_result = {"type": "winner", "winner_id": id}`
  - `:draw` -> `room.status = "finished"`, `room.game_result = {"type": "draw"}`
  """
  @impl true
  def check_status(%{winner: winner}) when is_binary(winner), do: {:winner, winner}
  def check_status(%{move_count: count}) when count >= @total_cells, do: :draw
  def check_status(_state), do: :ongoing

  @doc """
  内部状態（整数キーマップ・アトム等）を外部フロントエンド向けの JSON 互換マップへ変換します。

  REST (`GET /api/rooms/:id`) および WebSocket (`room_updated` / `phx_join` 応答) の
  `room.game_state` フィールドとしてクライアントへ配信されます。

  返却 JSON 例：
      {
        "rows": 6,
        "cols": 7,
        "board": [null, ..., "red", "yellow", ...],   // 長さ 42 (row * 7 + col)
        "players": { "red": "p_xxx", "yellow": "p_yyy" },
        "marks_by_player": { "p_xxx": "red", "p_yyy": "yellow" },
        "current_turn": "p_yyy",
        "current_mark": "yellow",
        "move_count": 2,
        "last_move": { "row": 5, "col": 3, "index": 38 },
        "winning_line": null,                         // 勝利時は揃ったインデックス配列 (例: [35,36,37,38])
        "winner": null
      }
  """
  @impl true
  def serialize_state(state) do
    board_list =
      Enum.map(0..(@total_cells - 1), fn pos ->
        case Map.get(state.board, pos) do
          nil -> nil
          mark -> Atom.to_string(mark)
        end
      end)

    marks_by_player =
      Map.new(state.marks_by_player, fn {player_id, mark} ->
        {player_id, Atom.to_string(mark)}
      end)

    %{
      rows: state.rows,
      cols: state.cols,
      board: board_list,
      players: %{
        red: state.players.red,
        yellow: state.players.yellow
      },
      marks_by_player: marks_by_player,
      current_turn: state.current_turn,
      current_mark: Atom.to_string(state.current_mark),
      move_count: state.move_count,
      last_move: state.last_move,
      winning_line: state.winning_line,
      winner: state.winner
    }
  end

  @doc """
  外部クライアントから WebSocket `"action"` イベントで送られた JSON マップを
  `handle_action/3` が扱う内部アクション `{:drop, col}` へ変換します。

  推奨ペイロード：
      {"type": "drop", "column": 3}

  簡易形式（`{"type": "drop", "col": 3}` / `{"column": 3}` / `{"col": 3}`）も受理します。
  想定外の形式は `{:error, :invalid_action}` を返します。
  """
  @impl true
  def parse_action(%{"type" => "drop", "column" => col}) when is_integer(col),
    do: {:ok, {:drop, col}}

  def parse_action(%{"type" => "drop", "col" => col}) when is_integer(col),
    do: {:ok, {:drop, col}}

  def parse_action(%{"column" => col}) when is_integer(col), do: {:ok, {:drop, col}}
  def parse_action(%{"col" => col}) when is_integer(col), do: {:ok, {:drop, col}}
  def parse_action(_), do: {:error, :invalid_action}

  # Private helpers

  defp extract_player_ids(players) when is_list(players) do
    Enum.map(players, fn
      %{id: id} -> id
      id when is_binary(id) -> id
      _ -> nil
    end)
  end

  defp extract_player_ids(_), do: []

  defp ensure_game_ongoing(state) do
    case check_status(state) do
      :ongoing -> :ok
      _ -> {:error, :game_already_finished}
    end
  end

  defp fetch_player_mark(%{marks_by_player: marks_by_player}, player_id) do
    case Map.fetch(marks_by_player, player_id) do
      {:ok, mark} -> {:ok, mark}
      :error -> {:error, :not_a_player}
    end
  end

  defp ensure_players_turn(%{current_turn: current_turn}, player_id)
       when current_turn == player_id,
       do: :ok

  defp ensure_players_turn(_state, _player_id), do: {:error, :not_your_turn}

  defp parse_column({:drop, col}) when is_integer(col) and col >= 0 and col < @cols,
    do: {:ok, col}

  defp parse_column(%{column: col}) when is_integer(col) and col >= 0 and col < @cols,
    do: {:ok, col}

  defp parse_column(col) when is_integer(col) and col >= 0 and col < @cols,
    do: {:ok, col}

  defp parse_column(_), do: {:error, :invalid_column}

  # 指定列の一番下の空き段（row = 5 から 0 へ向かって探索）を返す
  defp find_landing_row(board, col) do
    row =
      (@rows - 1)..0//-1
      |> Enum.find(fn r -> Map.get(board, r * @cols + col) == nil end)

    case row do
      nil -> {:error, :column_full}
      r -> {:ok, r}
    end
  end

  # 直前に置いた (row, col) から縦・横・斜めの4方向を走査し、4連以上なら座標リストを返す
  defp find_winning_line(board, row, col, mark) do
    Enum.find_value(@directions, fn {dr, dc} ->
      forward = collect_same(board, row + dr, col + dc, dr, dc, mark, [])
      backward = collect_same(board, row - dr, col - dc, -dr, -dc, mark, [])
      line = Enum.reverse(backward) ++ [row * @cols + col | forward]
      if length(line) >= 4, do: line, else: nil
    end)
  end

  defp collect_same(board, r, c, dr, dc, mark, acc)
       when r >= 0 and r < @rows and c >= 0 and c < @cols do
    idx = r * @cols + c

    if Map.get(board, idx) == mark do
      collect_same(board, r + dr, c + dc, dr, dc, mark, [idx | acc])
    else
      Enum.reverse(acc)
    end
  end

  defp collect_same(_board, _r, _c, _dr, _dc, _mark, acc), do: Enum.reverse(acc)

  defp opposite_mark(:red), do: :yellow
  defp opposite_mark(:yellow), do: :red
end

defmodule CaissaWeb.RoomLive do
  use CaissaWeb, :live_view

  alias Caissa.Games.{Chess, ConnectFour, Reversi}
  alias Caissa.Room.Manager
  alias CaissaWeb.GameBoards

  @random_titles ~w(Knight Rook Bishop Queen King Pawn Tactician Strategist)

  @impl true
  def mount(%{"id" => room_id} = params, _session, socket) do
    player_name = resolve_player_name(Map.get(params, "name"))

    if connected?(socket) do
      player_id = generate_player_id()
      Manager.subscribe_room(room_id)

      case Manager.join_room(room_id, %{id: player_id, name: player_name}) do
        {:ok, snapshot} ->
          {:ok,
           socket
           |> assign(:page_title, "ルーム #{room_id}")
           |> assign(:room_id, room_id)
           |> assign(:player_id, player_id)
           |> assign(:player_name, player_name)
           |> assign(:role_mode, :player)
           |> assign(:selected_square, nil)
           |> assign(:room, snapshot)}

        {:error, :room_full} ->
          case Manager.get_room_state(room_id) do
            {:ok, snapshot} ->
              {:ok,
               socket
               |> assign(:page_title, "ルーム #{room_id} (観戦)")
               |> assign(:room_id, room_id)
               |> assign(:player_id, player_id)
               |> assign(:player_name, player_name)
               |> assign(:role_mode, :spectator)
               |> assign(:selected_square, nil)
               |> assign(:room, snapshot)}

            {:error, :room_not_found} ->
              {:ok, redirect_not_found(socket, room_id)}
          end

        {:error, :room_not_found} ->
          {:ok, redirect_not_found(socket, room_id)}
      end
    else
      case Manager.get_room_state(room_id) do
        {:ok, snapshot} ->
          {:ok,
           socket
           |> assign(:page_title, "ルーム #{room_id}")
           |> assign(:room_id, room_id)
           |> assign(:player_id, nil)
           |> assign(:player_name, player_name)
           |> assign(:role_mode, :connecting)
           |> assign(:selected_square, nil)
           |> assign(:room, snapshot)}

        {:error, :room_not_found} ->
          {:ok, redirect_not_found(socket, room_id)}
      end
    end
  end

  @impl true
  def handle_params(%{"name" => _name}, _uri, socket) do
    if connected?(socket) do
      {:noreply, push_patch(socket, to: ~p"/rooms/#{socket.assigns.room_id}", replace: true)}
    else
      {:noreply, socket}
    end
  end

  def handle_params(_params, _uri, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("place", %{"pos" => pos_str}, socket) do
    with :player <- socket.assigns.role_mode,
         {pos, ""} <- Integer.parse(pos_str),
         {:ok, snapshot} <-
           Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, {:place, pos}) do
      {:noreply, assign(socket, :room, snapshot)}
    else
      {:error, :not_your_turn} ->
        {:noreply, put_flash(socket, :error, "相手の手番です。しばらくお待ちください。")}

      {:error, :cell_already_taken} ->
        {:noreply, put_flash(socket, :error, "そのマスにはすでに駒が置かれています。")}

      {:error, :illegal_move} ->
        {:noreply, put_flash(socket, :error, "そこには置けません。")}

      {:error, :game_not_started} ->
        {:noreply, put_flash(socket, :error, "対戦相手が参加するまでお待ちください。")}

      {:error, :game_already_finished} ->
        {:noreply, put_flash(socket, :info, "この対局はすでに終了しています。")}

      _ ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("drop", %{"col" => col_str}, socket) do
    with :player <- socket.assigns.role_mode,
         {col, ""} <- Integer.parse(col_str),
         {:ok, snapshot} <-
           Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, {:drop, col}) do
      {:noreply, assign(socket, :room, snapshot)}
    else
      {:error, :not_your_turn} ->
        {:noreply, put_flash(socket, :error, "相手の手番です。しばらくお待ちください。")}

      {:error, :column_full} ->
        {:noreply, put_flash(socket, :error, "その列はいっぱいです。別の列を選んでください。")}

      {:error, :game_not_started} ->
        {:noreply, put_flash(socket, :error, "対戦相手が参加するまでお待ちください。")}

      {:error, :game_already_finished} ->
        {:noreply, put_flash(socket, :info, "この対局はすでに終了しています。")}

      _ ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("select_square", %{"pos" => pos_str}, socket) do
    with :player <- socket.assigns.role_mode,
         true <- my_turn?(socket.assigns.room, socket.assigns.player_id),
         {pos, ""} <- Integer.parse(pos_str) do
      gs = socket.assigns.room.game_state
      selected = socket.assigns.selected_square
      legal_targets = if selected != nil, do: Map.get(gs.legal_moves, selected, []), else: []

      cond do
        selected != nil and pos in legal_targets ->
          case Manager.perform_action(
                 socket.assigns.room_id,
                 socket.assigns.player_id,
                 {:move, selected, pos}
               ) do
            {:ok, snapshot} ->
              {:noreply, socket |> assign(:room, snapshot) |> assign(:selected_square, nil)}

            {:error, _reason} ->
              {:noreply, put_flash(socket, :error, "その手は指せません。")}
          end

        selected == pos ->
          {:noreply, assign(socket, :selected_square, nil)}

        Map.has_key?(gs.legal_moves, pos) ->
          {:noreply, assign(socket, :selected_square, pos)}

        true ->
          {:noreply, assign(socket, :selected_square, nil)}
      end
    else
      _ -> {:noreply, socket}
    end
  end

  @impl true
  def handle_event("reset_game", _params, socket) do
    case Manager.reset_room(socket.assigns.room_id, socket.assigns.player_id) do
      {:ok, snapshot} ->
        {:noreply,
         socket
         |> assign(:room, snapshot)
         |> assign(:selected_square, nil)
         |> put_flash(:info, "盤面をリセットしました。新しい対局を開始します！")}

      {:error, :game_not_finished} ->
        {:noreply, put_flash(socket, :error, "対局中はリセットできません。")}

      {:error, :not_a_player} ->
        {:noreply, put_flash(socket, :error, "観戦中は再戦を開始できません。")}

      {:error, :not_enough_players} ->
        {:noreply, put_flash(socket, :error, "プレイヤーが揃っていません。")}

      {:error, :room_not_found} ->
        {:noreply, redirect_not_found(socket, socket.assigns.room_id)}
    end
  end

  @impl true
  def handle_info({:room_updated, snapshot}, socket) do
    {:noreply, socket |> assign(:room, snapshot) |> assign(:selected_square, nil)}
  end

  @impl true
  def handle_info({:room_closed, room_id}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "ルーム #{room_id} はタイムアウトまたは終了により閉じられました。")
     |> push_navigate(to: ~p"/")}
  end

  # View helpers

  defp redirect_not_found(socket, room_id) do
    socket
    |> put_flash(:error, "ルーム #{room_id} は見つかりませんでした。")
    |> push_navigate(to: ~p"/")
  end

  defp generate_player_id do
    "p_" <> Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)
  end

  defp resolve_player_name(name) when is_binary(name) do
    trimmed = String.trim(name)
    if trimmed == "", do: generate_random_name(), else: String.slice(trimmed, 0, 24)
  end

  defp resolve_player_name(_), do: generate_random_name()

  defp generate_random_name do
    "#{Enum.random(@random_titles)}-#{Enum.random(10..99)}"
  end

  defp player_by_id(players, id) do
    Enum.find(players, &(&1.id == id))
  end

  defp my_turn?(room, player_id) do
    room.status == :playing and
      is_map(room.game_state) and
      room.game_state.current_turn == player_id
  end

  defp role_symbol(:x), do: "×"
  defp role_symbol(:o), do: "○"
  defp role_symbol(:black), do: "●"
  defp role_symbol(:white), do: "○"
  defp role_symbol(:red), do: "赤"
  defp role_symbol(:yellow), do: "黄"
  defp role_symbol(:player_1), do: "1"
  defp role_symbol(:player_2), do: "2"
  defp role_symbol(_), do: "・"

  defp slot_badge(Chess, 0),
    do: {"♔", "bg-stone-200 text-slate-900 dark:bg-slate-200 dark:text-slate-900", "先攻 (白)"}

  defp slot_badge(Chess, 1),
    do: {"♚", "bg-slate-800 text-white dark:bg-slate-950 dark:text-white", "後攻 (黒)"}

  defp slot_badge(Reversi, 0), do: {"●", "bg-slate-900 text-white", "先攻 (黒)"}

  defp slot_badge(Reversi, 1),
    do: {"○", "bg-white text-slate-900 border border-slate-300", "後攻 (白)"}

  defp slot_badge(ConnectFour, 0), do: {"●", "bg-rose-500 text-white", "先攻 (赤)"}
  defp slot_badge(ConnectFour, 1), do: {"●", "bg-amber-400 text-slate-900", "後攻 (黄)"}

  defp slot_badge(_mod, 0),
    do: {"×", "bg-indigo-500/15 text-indigo-600 dark:text-indigo-400", "先攻 (Player 1)"}

  defp slot_badge(_mod, 1),
    do: {"○", "bg-rose-500/15 text-rose-500 dark:text-rose-400", "後攻 (Player 2)"}

  defp slot_badge(_mod, idx),
    do: {"#{idx + 1}", "bg-slate-200 text-slate-700", "Player #{idx + 1}"}

  defp current_turn_player(room) do
    if is_map(room.game_state) and room.game_state.current_turn do
      player_by_id(room.players, room.game_state.current_turn)
    else
      nil
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="space-y-6">
        <%!-- Room Top Bar --%>
        <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 px-5 py-4 shadow-sm">
          <div class="flex items-center gap-3 flex-wrap">
            <.link
              navigate={~p"/"}
              id="back-to-lobby-link"
              class="inline-flex items-center justify-center size-9 rounded-xl border border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-slate-800 transition"
              title="ロビーに戻る"
            >
              <.icon name="hero-arrow-left" class="size-4" />
            </.link>
            <div>
              <div class="flex items-center gap-2">
                <h1 class="text-lg font-bold tracking-tight text-slate-900 dark:text-white">
                  {@room.game_metadata.name}
                </h1>
                <span
                  id="room-id-badge"
                  class="font-mono text-xs font-semibold px-2 py-0.5 rounded-md bg-slate-100 dark:bg-slate-800 text-slate-700 dark:text-slate-300 border border-slate-200 dark:border-slate-700"
                >
                  #{@room_id}
                </span>
                <%= if @role_mode == :spectator do %>
                  <span
                    id="spectator-badge"
                    class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs font-medium bg-sky-500/15 text-sky-700 dark:text-sky-300"
                  >
                    <.icon name="hero-eye" class="size-3.5" /> 観戦モード
                  </span>
                <% end %>
              </div>
            </div>
          </div>

          <div class="flex items-center gap-2.5">
            <button
              id="copy-room-url-btn"
              type="button"
              phx-hook=".CopyRoomUrl"
              class="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-slate-800/80 hover:bg-slate-100 dark:hover:bg-slate-800 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 transition cursor-pointer"
            >
              <.icon name="hero-link" class="size-4" />
              <span data-copy-label>招待URLをコピー</span>
            </button>
          </div>
        </div>

        <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyRoomUrl">
          export default {
            mounted() {
              this.el.addEventListener("click", () => {
                const url = window.location.href;
                const label = this.el.querySelector("[data-copy-label]");
                if (navigator.clipboard && navigator.clipboard.writeText) {
                  navigator.clipboard.writeText(url).then(() => {
                    if (label) {
                      const original = label.textContent;
                      label.textContent = "コピーしました！";
                      setTimeout(() => { label.textContent = original; }, 1800);
                    }
                  });
                }
              });
            }
          }
        </script>

        <%!-- Main Arena Grid --%>
        <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
          <%!-- Board Section --%>
          <section class="lg:col-span-7 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-6 sm:p-8 shadow-sm flex flex-col items-center space-y-6">
            <%!-- Status / Turn Banner --%>
            <div id="game-status-banner" class="w-full">
              <%= cond do %>
                <% @room.status == :waiting -> %>
                  <div class="flex items-center justify-center gap-2.5 rounded-xl bg-amber-500/10 border border-amber-500/25 px-4 py-3 text-sm font-medium text-amber-800 dark:text-amber-200">
                    <span class="size-2.5 rounded-full bg-amber-500 animate-ping"></span>
                    <span>対戦相手を待っています… 別タブまたは別ブラウザでURLを開いてください</span>
                  </div>
                <% @room.status == :finished -> %>
                  <%= case @room.game_result do %>
                    <% {:winner, winner_id} -> %>
                      <% winner = player_by_id(@room.players, winner_id) %>
                      <div class="flex items-center justify-center gap-2.5 rounded-xl bg-emerald-500/15 border border-emerald-500/30 px-4 py-3 text-base font-bold text-emerald-800 dark:text-emerald-200">
                        <.icon name="hero-trophy-solid" class="size-5 text-amber-500" />
                        <%= if winner_id == @player_id do %>
                          <span>あなたの勝利です！</span>
                        <% else %>
                          <span>{if(winner, do: winner.name, else: "プレイヤー")} さんの勝利！</span>
                        <% end %>
                      </div>
                    <% :draw -> %>
                      <div class="flex items-center justify-center gap-2.5 rounded-xl bg-slate-500/15 border border-slate-500/30 px-4 py-3 text-base font-bold text-slate-700 dark:text-slate-200">
                        <.icon name="hero-scale" class="size-5" />
                        <span>引き分けです！</span>
                      </div>
                  <% end %>
                <% my_turn?(@room, @player_id) -> %>
                  <div class="flex items-center justify-center gap-2.5 rounded-xl bg-indigo-500/15 border border-indigo-500/30 px-4 py-3 text-sm font-bold text-indigo-800 dark:text-indigo-200">
                    <span class="size-2.5 rounded-full bg-indigo-500 animate-pulse"></span>
                    <span>
                      あなたの番です（{role_symbol(@room.game_state.current_mark)}）— マスを選んでください
                    </span>
                  </div>
                <% true -> %>
                  <% turn_player = current_turn_player(@room) %>
                  <div class="flex items-center justify-center gap-2.5 rounded-xl bg-slate-100 dark:bg-slate-800/80 border border-slate-200 dark:border-slate-700 px-4 py-3 text-sm font-medium text-slate-700 dark:text-slate-300">
                    <.icon name="hero-clock" class="size-4 text-slate-400" />
                    <span>
                      {if(turn_player, do: turn_player.name, else: "相手")} さんの手番です（{role_symbol(
                        @room.game_state.current_mark
                      )}）
                    </span>
                  </div>
              <% end %>
            </div>

            <%!-- Game Board Component --%>
            <GameBoards.board
              room={@room}
              player_id={@player_id}
              role_mode={@role_mode}
              selected_square={@selected_square}
            />

            <%!-- Rematch / Reset Action --%>
            <%= if @room.status == :finished and @role_mode == :player do %>
              <div class="pt-2">
                <button
                  id="reset-room-btn"
                  type="button"
                  phx-click="reset_game"
                  class="inline-flex items-center gap-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 active:scale-[0.98] px-6 py-3 text-sm font-semibold text-white shadow-sm shadow-indigo-600/30 transition cursor-pointer"
                >
                  <.icon name="hero-arrow-path" class="size-4" />
                  <span>もう一度対戦する（リセット）</span>
                </button>
              </div>
            <% end %>
          </section>

          <%!-- Sidebar: Players & Room Info --%>
          <aside class="lg:col-span-5 space-y-5">
            <div class="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-6 shadow-sm space-y-4">
              <div class="flex items-center justify-between">
                <h2 class="text-base font-semibold text-slate-900 dark:text-white flex items-center gap-2">
                  <.icon name="hero-users" class="size-5 text-indigo-500" />
                  <span>参加プレイヤー</span>
                </h2>
                <span class="text-xs font-medium text-slate-500 dark:text-slate-400">
                  {length(@room.players)} / {@room.max_players}
                </span>
              </div>

              <div id="players-list" class="space-y-3">
                <%= for idx <- 0..(@room.max_players - 1) do %>
                  <% player = Enum.at(@room.players, idx) %>
                  <% is_me = player != nil and player.id == @player_id %>
                  <% is_turn =
                    player != nil and @room.status == :playing and is_map(@room.game_state) and
                      @room.game_state.current_turn == player.id %>

                  <div
                    id={"player-slot-#{idx + 1}"}
                    class={[
                      "flex items-center justify-between gap-3 rounded-xl border p-3.5 transition",
                      if(is_turn,
                        do: "border-indigo-500/70 bg-indigo-50/60 dark:bg-indigo-950/30 shadow-sm",
                        else:
                          "border-slate-200 dark:border-slate-800 bg-slate-50/60 dark:bg-slate-950/50"
                      )
                    ]}
                  >
                    <% {badge_sym, badge_cls, slot_label} = slot_badge(@room.game_module, idx) %>
                    <div class="flex items-center gap-3 min-w-0">
                      <div class={[
                        "size-10 rounded-xl flex items-center justify-center text-xl font-black shrink-0",
                        badge_cls
                      ]}>
                        {badge_sym}
                      </div>
                      <div class="min-w-0">
                        <%= if player do %>
                          <div class="flex items-center gap-1.5">
                            <span class="text-sm font-semibold text-slate-900 dark:text-white truncate">
                              {player.name}
                            </span>
                            <%= if is_me do %>
                              <span class="px-1.5 py-0.5 rounded text-[10px] font-bold bg-indigo-600 text-white">
                                あなた
                              </span>
                            <% end %>
                          </div>
                          <div class="text-xs text-slate-500 dark:text-slate-400">
                            {slot_label}
                          </div>
                        <% else %>
                          <div class="text-sm font-medium text-slate-400 italic">
                            参加待ち…
                          </div>
                          <div class="text-xs text-slate-400">
                            {slot_label}
                          </div>
                        <% end %>
                      </div>
                    </div>

                    <%= if is_turn do %>
                      <span class="shrink-0 inline-flex items-center gap-1 px-2 py-1 rounded-full text-[11px] font-semibold bg-indigo-600 text-white">
                        手番
                      </span>
                    <% end %>
                  </div>
                <% end %>
              </div>
            </div>

            <%!-- Engine Info Card --%>
            <div class="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-5 shadow-sm space-y-2.5 text-xs text-slate-600 dark:text-slate-400">
              <div class="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                <.icon name="hero-cpu-chip" class="size-4 text-emerald-500" />
                <span>ルームプロセス情報</span>
              </div>
              <div class="flex justify-between">
                <span>ルールモジュール</span>
                <span class="font-mono text-slate-800 dark:text-slate-200">
                  {inspect(@room.game_module)}
                </span>
              </div>
              <div class="flex justify-between">
                <span>PubSub トピック</span>
                <span class="font-mono text-slate-800 dark:text-slate-200">
                  {Caissa.Room.Server.room_topic(@room_id)}
                </span>
              </div>
              <div class="flex justify-between">
                <span>自動解放タイムアウト</span>
                <span>30分（無操作時）</span>
              </div>
            </div>
          </aside>
        </div>
      </div>
    </Layouts.app>
    """
  end
end

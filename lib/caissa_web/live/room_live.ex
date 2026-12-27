defmodule CaissaWeb.RoomLive do
  use CaissaWeb, :live_view

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias CaissaWeb.GameBoards
  alias CaissaWeb.GamePresentation
  alias CaissaWeb.RoomSerializer
  alias CaissaWeb.Seat

  @impl true
  def mount(%{"id" => room_id} = params, _session, socket) do
    if connected?(socket) do
      player = Seat.player(room_id, seat_token(socket, room_id), Map.get(params, "name"))
      Manager.subscribe_room(room_id)

      case Manager.join_room(room_id, player, connection: self()) do
        {:ok, snapshot} ->
          token = Seat.sign(room_id, player.id)

          {:ok,
           socket
           |> assign_room(snapshot, player.id, :player)
           |> push_event("seat", %{room_id: room_id, token: token})}

        {:error, reason} when reason in [:room_full, :game_in_progress] ->
          {:ok, mount_viewer(socket, room_id, player.id, :spectator)}

        {:error, _reason} ->
          {:ok, redirect_not_found(socket, room_id)}
      end
    else
      {:ok, mount_viewer(socket, room_id, nil, :connecting)}
    end
  end

  defp mount_viewer(socket, room_id, player_id, role_mode) do
    case Manager.get_room_state(room_id) do
      {:ok, snapshot} -> assign_room(socket, snapshot, player_id, role_mode)
      {:error, _reason} -> redirect_not_found(socket, room_id)
    end
  end

  defp assign_room(socket, snapshot, player_id, role_mode) do
    suffix = if role_mode == :spectator, do: " (観戦)", else: ""

    socket
    |> assign(:page_title, "ルーム #{snapshot.room_id}#{suffix}")
    |> assign(:room_id, snapshot.room_id)
    |> assign(:player_id, player_id)
    |> assign(:role_mode, role_mode)
    |> clear_selection()
    |> assign_snapshot(snapshot)
  end

  # The only place that assigns :room, so hidden information never reaches the template
  defp assign_snapshot(socket, snapshot) do
    viewer =
      if socket.assigns.role_mode == :player, do: socket.assigns.player_id, else: :spectator

    assign(socket, :room, Games.view(snapshot, viewer))
  end

  # Tokens are kept per browser tab (see assets/js/app.js), so a reload returns to the
  # same seat while a second tab still joins as another player
  defp seat_token(socket, room_id) do
    case get_connect_params(socket) do
      %{"seats" => %{^room_id => token}} -> token
      _ -> nil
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

  # Boards send the same JSON payload as external clients (see GameBoards.act/1)
  @impl true
  def handle_event("game_action", payload, %{assigns: %{role_mode: :player}} = socket) do
    result =
      with {:ok, action} <- RoomSerializer.parse_action(socket.assigns.room.game_module, payload) do
        Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, action)
      end

    {:noreply, apply_result(socket, result)}
  end

  def handle_event("game_action", _payload, socket), do: {:noreply, socket}

  @impl true
  def handle_event("select_square", %{"pos" => pos_str}, socket) do
    with :player <- socket.assigns.role_mode,
         true <- my_turn?(socket.assigns.room, socket.assigns.player_id),
         {pos, ""} <- Integer.parse(pos_str) do
      gs = socket.assigns.room.game_state
      selected = socket.assigns.selected_square
      legal_targets = if selected != nil, do: Map.get(gs.legal_moves, selected, []), else: []

      cond do
        selected != nil and pos in legal_targets and
            Games.Chess.promotion?(gs.board, selected, pos) ->
          # The board asks for the piece, then sends the move as a game action
          {:noreply, assign(socket, :promotion_square, pos)}

        selected != nil and pos in legal_targets ->
          result =
            Manager.perform_action(
              socket.assigns.room_id,
              socket.assigns.player_id,
              {:move, selected, pos}
            )

          {:noreply, apply_result(socket, result)}

        selected != pos and Map.has_key?(gs.legal_moves, pos) ->
          {:noreply, socket |> clear_selection() |> assign(:selected_square, pos)}

        true ->
          {:noreply, clear_selection(socket)}
      end
    else
      _ -> {:noreply, socket}
    end
  end

  @impl true
  def handle_event("start_game", _params, socket) do
    result = Manager.start_game(socket.assigns.room_id, socket.assigns.player_id)
    {:noreply, apply_result(socket, result)}
  end

  @impl true
  def handle_event("add_bot", _params, socket) do
    result = Manager.add_bot(socket.assigns.room_id, socket.assigns.player_id)
    {:noreply, apply_result(socket, result)}
  end

  @impl true
  def handle_event("remove_bot", %{"bot-id" => bot_id}, socket) do
    result = Manager.remove_bot(socket.assigns.room_id, socket.assigns.player_id, bot_id)
    {:noreply, apply_result(socket, result)}
  end

  @impl true
  def handle_event("leave_room", _params, socket) do
    if socket.assigns.role_mode == :player do
      Manager.leave_room(socket.assigns.room_id, socket.assigns.player_id)
    end

    {:noreply, push_navigate(socket, to: ~p"/")}
  end

  @impl true
  def handle_event("reset_game", _params, socket) do
    result = Manager.reset_room(socket.assigns.room_id, socket.assigns.player_id)
    {:noreply, apply_result(socket, result)}
  end

  defp apply_result(socket, {:ok, snapshot}) do
    socket |> assign_snapshot(snapshot) |> clear_selection() |> clear_flash()
  end

  defp apply_result(socket, {:error, :room_not_found}) do
    redirect_not_found(socket, socket.assigns.room_id)
  end

  defp apply_result(socket, {:error, reason}) do
    put_flash(socket, :error, GamePresentation.error_message(reason))
  end

  defp clear_selection(socket), do: assign(socket, selected_square: nil, promotion_square: nil)

  @impl true
  def handle_info({:room_updated, snapshot}, socket) do
    {:noreply,
     socket
     |> assign(:role_mode, current_role(socket.assigns, snapshot))
     |> assign_snapshot(snapshot)
     |> clear_selection()}
  end

  @impl true
  def handle_info({:room_closed, room_id}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "ルーム #{room_id} はタイムアウトまたは終了により閉じられました。")
     |> push_navigate(to: ~p"/")}
  end

  # View helpers

  # The same seat can be given up from another connection
  defp current_role(%{role_mode: :player, player_id: player_id}, snapshot) do
    case player_by_id(snapshot.players, player_id) do
      %{presence: presence} when presence != :left -> :player
      _ -> :spectator
    end
  end

  defp current_role(%{role_mode: role_mode}, _snapshot), do: role_mode

  defp redirect_not_found(socket, room_id) do
    socket
    |> put_flash(:error, "ルーム #{room_id} は見つかりませんでした。")
    |> push_navigate(to: ~p"/")
  end

  defp player_by_id(players, id) do
    Enum.find(players, &(&1.id == id))
  end

  defp my_turn?(room, player_id), do: player_id in Games.active_players(room)

  defp waiting_message(room, player_id) do
    seated = length(room.players)

    cond do
      room.can_start and room.host_id == player_id ->
        "このまま開始するか、参加を待てます（#{seated} / #{room.max_players}人）"

      room.can_start ->
        "ホストの開始を待っています（#{seated} / #{room.max_players}人）"

      true ->
        "対戦相手を待っています（#{seated} / #{room.max_players}人）… 別タブまたは別ブラウザでURLを開いてください"
    end
  end

  defp presence_label(:disconnected), do: "再接続待ち"
  defp presence_label(:substituted), do: "ボットが代打中"
  defp presence_label(:left), do: "退出"

  defp can_change_bots?(room, player_id) do
    # Both are nil before the page connects
    room.status != :playing and player_id != nil and room.host_id == player_id
  end

  defp can_add_bot?(room, player_id) do
    can_change_bots?(room, player_id) and Games.supports_bots?(room.game_module) and
      Enum.count(room.players, &(&1.presence != :left)) < room.max_players
  end

  # Nobody can join during a match, so empty seats are only shown outside of one
  defp seat_count(%{status: :playing, players: players}), do: length(players)
  defp seat_count(room), do: room.max_players

  defp turn_message(room, player_id) do
    active = Games.active_players(room)
    others = Enum.map(List.delete(active, player_id), &player_name(room, &1))

    cond do
      player_id in active -> "あなたの番です"
      match?([_], others) -> "#{hd(others)} さんの番です"
      others != [] -> "他の#{length(others)}人を待っています"
      true -> "対局中です"
    end
  end

  defp player_name(room, player_id) do
    case player_by_id(room.players, player_id) do
      nil -> "プレイヤー"
      player -> player.name
    end
  end

  # Standard competition ranking: two players tied for 1st are followed by 3rd
  defp ranked_groups(rankings) do
    {groups, _next} =
      Enum.map_reduce(rankings, 1, fn ids, rank -> {{rank, ids}, rank + length(ids)} end)

    groups
  end

  defp remaining_ms(expires_at) do
    max(0, DateTime.diff(expires_at, DateTime.utc_now(), :millisecond))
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
            <button
              :if={@role_mode == :player}
              id="leave-room-btn"
              type="button"
              phx-click="leave_room"
              data-confirm={@room.status == :playing && "対局中に退出すると棄権になります。退出しますか？"}
              class="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-slate-700 px-3.5 py-2 text-xs font-semibold text-rose-600 dark:text-rose-400 hover:bg-rose-50 dark:hover:bg-rose-950/40 transition cursor-pointer"
            >
              <.icon name="hero-arrow-right-start-on-rectangle" class="size-4" />
              <span>退出する</span>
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
        <script :type={Phoenix.LiveView.ColocatedHook} name=".Countdown">
          export default {
            mounted() {
              this.start()
              this.interval = setInterval(() => this.show(), 250)
            },
            updated() {
              // Other updates re-send the element; only a new deadline restarts the countdown
              if (this.el.dataset.expiresAt !== this.expiresAt) this.start()
            },
            destroyed() {
              clearInterval(this.interval)
            },
            start() {
              // Count from the server's remaining time, so a wrong device clock does not matter
              this.expiresAt = this.el.dataset.expiresAt
              this.endsAt = performance.now() + Number(this.el.dataset.remainingMs)
              this.show()
            },
            show() {
              const seconds = Math.max(0, Math.ceil((this.endsAt - performance.now()) / 1000))
              this.el.textContent = `残り${seconds}秒`
              this.el.classList.toggle("text-rose-600", seconds <= 10)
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
                    <span>
                      {waiting_message(@room, @player_id)}
                    </span>
                  </div>
                  <button
                    :if={@room.can_start and @room.host_id == @player_id}
                    id="start-game-btn"
                    type="button"
                    phx-click="start_game"
                    class="mt-3 w-full inline-flex items-center justify-center gap-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 active:scale-[0.99] px-4 py-3 text-sm font-semibold text-white shadow-sm shadow-indigo-600/25 transition cursor-pointer"
                  >
                    <.icon name="hero-play-solid" class="size-4" />
                    <span>{length(@room.players)}人で開始する</span>
                  </button>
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
                    <% {:finished, %{rankings: rankings}} -> %>
                      <ol
                        id="game-rankings"
                        class="rounded-xl bg-emerald-500/10 border border-emerald-500/30 divide-y divide-emerald-500/20 text-sm text-slate-800 dark:text-slate-100"
                      >
                        <li
                          :for={{rank, ids} <- ranked_groups(rankings)}
                          class={["flex items-baseline gap-3 px-4 py-2.5", rank == 1 && "font-bold"]}
                        >
                          <span class="w-8 shrink-0 tabular-nums">{rank}位</span>
                          <span class="min-w-0 break-words">
                            {Enum.map_join(ids, "、", &player_name(@room, &1))}
                          </span>
                          <span
                            :if={@player_id in ids}
                            class="shrink-0 px-1.5 py-0.5 rounded text-[10px] font-bold bg-indigo-600 text-white"
                          >
                            あなた
                          </span>
                        </li>
                      </ol>
                    <% _ -> %>
                      <div
                        id="game-aborted"
                        class="flex items-center justify-center gap-2.5 rounded-xl bg-slate-500/15 border border-slate-500/30 px-4 py-3 text-base font-bold text-slate-700 dark:text-slate-200"
                      >
                        <.icon name="hero-no-symbol" class="size-5" />
                        <span>対局は中断されました</span>
                      </div>
                  <% end %>
                <% true -> %>
                  <% mine? = my_turn?(@room, @player_id) %>
                  <div class={[
                    "flex items-center justify-center gap-2.5 rounded-xl border px-4 py-3 text-sm",
                    if(mine?,
                      do:
                        "bg-indigo-500/15 border-indigo-500/30 font-bold text-indigo-800 dark:text-indigo-200",
                      else:
                        "bg-slate-100 dark:bg-slate-800/80 border-slate-200 dark:border-slate-700 font-medium text-slate-700 dark:text-slate-300"
                    )
                  ]}>
                    <span
                      :if={mine?}
                      class="size-2.5 rounded-full bg-indigo-500 animate-pulse motion-reduce:animate-none"
                    ></span>
                    <.icon :if={!mine?} name="hero-clock" class="size-4 text-slate-400" />
                    <span id="turn-message">{turn_message(@room, @player_id)}</span>
                    <span
                      :for={{name, expires_at} <- @room.timers}
                      id={"timer-#{name}"}
                      phx-hook=".Countdown"
                      phx-update="ignore"
                      data-expires-at={DateTime.to_iso8601(expires_at)}
                      data-remaining-ms={remaining_ms(expires_at)}
                      class="tabular-nums font-semibold"
                    ></span>
                  </div>
              <% end %>
            </div>

            <%!-- Game Board Component --%>
            <GameBoards.board
              room={@room}
              player_id={@player_id}
              role_mode={@role_mode}
              selected_square={@selected_square}
              promotion_square={@promotion_square}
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
                  {length(@room.players)} / {seat_count(@room)}
                </span>
              </div>

              <div id="players-list" class="space-y-3">
                <%= for idx <- 0..(seat_count(@room) - 1) do %>
                  <% player = Enum.at(@room.players, idx) %>
                  <% is_me = player != nil and player.id == @player_id %>
                  <% is_turn = player != nil and my_turn?(@room, player.id) %>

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
                    <% seat = GamePresentation.seat(@room.game_module, idx) %>
                    <div class="flex items-center gap-3 min-w-0">
                      <div class={[
                        "size-10 rounded-xl flex items-center justify-center text-xl font-black shrink-0",
                        seat.class
                      ]}>
                        {seat.symbol}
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
                            <span
                              :if={player.bot?}
                              class="shrink-0 px-1.5 py-0.5 rounded text-[10px] font-bold bg-slate-200 text-slate-700 dark:bg-slate-700 dark:text-slate-200"
                            >
                              ボット
                            </span>
                            <span
                              :if={player.presence != :connected}
                              id={"player-presence-#{idx + 1}"}
                              class="shrink-0 px-1.5 py-0.5 rounded text-[10px] font-bold bg-amber-500/15 text-amber-700 dark:text-amber-300"
                            >
                              {presence_label(player.presence)}
                            </span>
                          </div>
                          <div class="text-xs text-slate-500 dark:text-slate-400">
                            {seat.label}
                          </div>
                        <% else %>
                          <div class="text-sm font-medium text-slate-400 italic">
                            参加待ち…
                          </div>
                          <div class="text-xs text-slate-400">
                            {seat.label}
                          </div>
                        <% end %>
                      </div>
                    </div>

                    <%= if is_turn do %>
                      <span class="shrink-0 inline-flex items-center gap-1 px-2 py-1 rounded-full text-[11px] font-semibold bg-indigo-600 text-white">
                        手番
                      </span>
                    <% end %>
                    <button
                      :if={
                        player && player.bot? && player.presence != :left &&
                          can_change_bots?(@room, @player_id)
                      }
                      id={"remove-bot-#{idx + 1}"}
                      type="button"
                      phx-click="remove_bot"
                      phx-value-bot-id={player.id}
                      aria-label={"#{player.name} を外す"}
                      class="shrink-0 rounded-lg p-1.5 text-slate-500 hover:text-rose-600 hover:bg-rose-500/10 dark:text-slate-400 dark:hover:text-rose-400 transition-colors cursor-pointer"
                    >
                      <.icon name="hero-x-mark" class="size-4" />
                    </button>
                  </div>
                <% end %>
              </div>

              <button
                :if={can_add_bot?(@room, @player_id)}
                id="add-bot-btn"
                type="button"
                phx-click="add_bot"
                class="w-full inline-flex items-center justify-center gap-2 rounded-xl border border-slate-300 dark:border-slate-700 px-4 py-2.5 text-sm font-semibold text-slate-700 dark:text-slate-200 hover:border-indigo-500 hover:text-indigo-700 dark:hover:text-indigo-300 transition-colors cursor-pointer"
              >
                <.icon name="hero-plus" class="size-4" />
                <span>ボットを追加</span>
              </button>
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

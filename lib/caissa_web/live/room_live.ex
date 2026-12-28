defmodule CaissaWeb.RoomLive do
  use CaissaWeb, :live_view

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias CaissaWeb.GamePresentation
  alias CaissaWeb.Mount
  alias CaissaWeb.RoomSerializer
  alias CaissaWeb.Seat

  @impl true
  def mount(%{"id" => room_id} = params, _session, socket) do
    if connected?(socket) do
      player = Seat.player(socket, room_id, seat_token(socket, room_id), params["name"])
      Manager.subscribe_room(room_id)

      case Manager.join_room(room_id, player, connection: self()) do
        {:ok, snapshot} ->
          token = Seat.sign(socket, room_id, player.id)

          {:ok,
           socket
           |> assign_room(snapshot, player.id, :player)
           |> push_event("caissa:seat", %{room_id: room_id, token: token})}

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
    |> assign(:ui, %{})
    |> assign_snapshot(snapshot)
  end

  # The only place that assigns :room, so hidden information never reaches the template
  defp assign_snapshot(socket, snapshot) do
    viewer =
      if socket.assigns.role_mode == :player, do: socket.assigns.player_id, else: :spectator

    can_act? = viewer in Games.active_players(snapshot)

    socket
    |> push_changes(snapshot, viewer, can_act?)
    |> assign(:room, Games.view(snapshot, viewer))
    |> assign(:can_act?, can_act?)
    |> assign(:ui, if(can_act?, do: socket.assigns.ui, else: %{}))
  end

  # Browser events for sounds and notifications, see docs/installation.md. There are none for
  # what is already on the page when it opens
  defp push_changes(%{assigns: %{room: room} = assigns} = socket, snapshot, viewer, can_act?) do
    cond do
      room.status == :playing and snapshot.status == :finished ->
        push_event(socket, "caissa:finished", %{result: result_for(snapshot.game_result, viewer)})

      can_act? and not assigns.can_act? ->
        push_event(socket, "caissa:turn", %{})

      true ->
        socket
    end
  end

  defp push_changes(socket, _snapshot, _viewer, _can_act?), do: socket

  defp result_for(:draw, _viewer), do: "draw"
  defp result_for({:finished, %{rankings: [_everyone]}}, _viewer), do: "draw"
  defp result_for({:winner, viewer}, viewer), do: "win"

  defp result_for({:finished, %{rankings: [first | _]}}, viewer) when is_binary(viewer),
    do: if(viewer in first, do: "win", else: "lose")

  defp result_for({:winner, _winner_id}, viewer) when is_binary(viewer), do: "lose"
  # Aborted, or watched by a spectator
  defp result_for(_result, _viewer), do: "over"

  # Tokens are kept per browser tab (see assets/js/caissa.js), so a reload returns to the
  # same seat while a second tab still joins as another player
  defp seat_token(socket, room_id) do
    case get_connect_params(socket) do
      %{"caissa_seats" => %{^room_id => token}} -> token
      _ -> nil
    end
  end

  @impl true
  def handle_params(%{"name" => _name}, _uri, socket) do
    if connected?(socket) do
      {:noreply,
       push_patch(socket,
         to: Mount.room_path(socket.assigns.caissa, socket.assigns.room_id),
         replace: true
       )}
    else
      {:noreply, socket}
    end
  end

  def handle_params(_params, _uri, socket) do
    {:noreply, socket}
  end

  # Boards send the same JSON payload as external clients (see GameBoard.act/1)
  @impl true
  def handle_event("game_action", payload, %{assigns: %{role_mode: :player}} = socket) do
    result =
      with {:ok, action} <- RoomSerializer.parse_action(socket.assigns.room.game_module, payload) do
        Manager.perform_action(socket.assigns.room_id, socket.assigns.player_id, action)
      end

    {:noreply, apply_result(socket, result)}
  end

  def handle_event("game_action", _payload, socket), do: {:noreply, socket}

  # State of the board that only matters to this viewer (see GameBoard.set_ui/1)
  @impl true
  def handle_event("board_ui", values, %{assigns: %{can_act?: true}} = socket) do
    {:noreply, assign(socket, :ui, values)}
  end

  def handle_event("board_ui", _values, socket), do: {:noreply, socket}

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

    {:noreply, push_navigate(socket, to: Mount.lobby_path(socket.assigns.caissa))}
  end

  @impl true
  def handle_event("reset_game", _params, socket) do
    result = Manager.reset_room(socket.assigns.room_id, socket.assigns.player_id)
    {:noreply, apply_result(socket, result)}
  end

  defp apply_result(socket, {:ok, snapshot}) do
    socket |> assign(:ui, %{}) |> assign_snapshot(snapshot) |> clear_flash()
  end

  defp apply_result(socket, {:error, :room_not_found}) do
    redirect_not_found(socket, socket.assigns.room_id)
  end

  defp apply_result(socket, {:error, reason}) do
    put_flash(
      socket,
      :error,
      GamePresentation.error_message(socket.assigns.room.game_module, reason)
    )
  end

  @impl true
  def handle_info({:room_updated, snapshot}, socket) do
    {:noreply,
     socket
     |> assign(:role_mode, current_role(socket.assigns, snapshot))
     |> assign_snapshot(snapshot)}
  end

  @impl true
  def handle_info({:room_closed, room_id}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "ルーム #{room_id} はタイムアウトまたは終了により閉じられました。")
     |> push_navigate(to: Mount.lobby_path(socket.assigns.caissa))}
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
    |> push_navigate(to: Mount.lobby_path(socket.assigns.caissa))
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
    <Layouts.app flash={@flash} caissa={@caissa} game_module={@room.game_module}>
      <div class="caissa-stack">
        <div class="caissa-card caissa-room-bar">
          <div>
            <.link
              navigate={Mount.lobby_path(@caissa)}
              id="back-to-lobby-link"
              class="caissa-button"
              title="ロビーに戻る"
              aria-label="ロビーに戻る"
            >
              <.icon name="arrow-left" />
            </.link>
            <h1>{@room.game_metadata.name}</h1>
            <span id="room-id-badge" class="caissa-room-id">#{@room_id}</span>
            <span
              :if={@role_mode == :spectator}
              id="spectator-badge"
              class="caissa-badge"
              data-tone="info"
            >
              <.icon name="eye" /> 観戦モード
            </span>
          </div>

          <div>
            <button id="copy-room-url-btn" type="button" phx-hook=".CopyRoomUrl" class="caissa-button">
              <.icon name="link" /> <span data-copy-label>招待URLをコピー</span>
            </button>
            <button
              :if={@role_mode == :player}
              id="leave-room-btn"
              type="button"
              phx-click="leave_room"
              data-confirm={@room.status == :playing && "対局中に退出すると棄権になります。退出しますか？"}
              class="caissa-button caissa-danger"
            >
              <.icon name="arrow-right-start-on-rectangle" /> 退出する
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
              this.el.classList.toggle("caissa-urgent", seconds <= 10)
            }
          }
        </script>

        <div class="caissa-columns">
          <section class="caissa-card caissa-arena">
            <div id="game-status-banner" class="caissa-status">
              <%= cond do %>
                <% @room.status == :waiting -> %>
                  <div class="caissa-banner" data-tone="warning">
                    <span class="caissa-dot"></span>
                    <span>{waiting_message(@room, @player_id)}</span>
                  </div>
                  <button
                    :if={@room.can_start and @room.host_id == @player_id}
                    id="start-game-btn"
                    type="button"
                    phx-click="start_game"
                    class="caissa-button caissa-primary caissa-wide"
                  >
                    <.icon name="play" /> {length(@room.players)}人で開始する
                  </button>
                <% @room.status == :finished -> %>
                  <.result room={@room} player_id={@player_id} />
                <% true -> %>
                  <% mine? = my_turn?(@room, @player_id) %>
                  <div class="caissa-banner" data-tone={mine? && "accent"}>
                    <span :if={mine?} class="caissa-dot"></span>
                    <.icon :if={!mine?} name="clock" />
                    <span id="turn-message">{turn_message(@room, @player_id)}</span>
                    <span
                      :for={{name, expires_at} <- @room.timers}
                      id={"timer-#{name}"}
                      phx-hook=".Countdown"
                      phx-update="ignore"
                      data-expires-at={DateTime.to_iso8601(expires_at)}
                      data-remaining-ms={remaining_ms(expires_at)}
                    ></span>
                  </div>
              <% end %>
            </div>

            <GamePresentation.board
              room={@room}
              player_id={@player_id}
              can_act?={@can_act?}
              ui={@ui}
            />

            <button
              :if={@room.status == :finished and @role_mode == :player}
              id="reset-room-btn"
              type="button"
              phx-click="reset_game"
              class="caissa-button caissa-primary caissa-wide"
            >
              <.icon name="arrow-path" /> もう一度対戦する（リセット）
            </button>
          </section>

          <aside class="caissa-stack">
            <section class="caissa-card">
              <div class="caissa-card-title" data-tone="accent">
                <.icon name="users" />
                <h2>参加プレイヤー</h2>
                <small>{length(@room.players)} / {seat_count(@room)}</small>
              </div>

              <div id="players-list" class="caissa-players">
                <.seat
                  :for={index <- 0..(seat_count(@room) - 1)}
                  room={@room}
                  index={index}
                  player={Enum.at(@room.players, index)}
                  viewer_id={@player_id}
                />
              </div>

              <button
                :if={can_add_bot?(@room, @player_id)}
                id="add-bot-btn"
                type="button"
                phx-click="add_bot"
                class="caissa-button caissa-wide"
              >
                <.icon name="plus" /> ボットを追加
              </button>
            </section>

            <section class="caissa-card caissa-facts">
              <h2><.icon name="cpu-chip" /> ルームプロセス情報</h2>
              <dl>
                <div>
                  <dt>ルールモジュール</dt>
                  <dd><code>{inspect(@room.game_module)}</code></dd>
                </div>
                <div>
                  <dt>PubSub トピック</dt>
                  <dd><code>{Caissa.Room.Server.room_topic(@room_id)}</code></dd>
                </div>
                <div>
                  <dt>自動解放タイムアウト</dt>
                  <dd>30分（無操作時）</dd>
                </div>
              </dl>
            </section>
          </aside>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :room, :map, required: true
  attr :player_id, :string, required: true

  defp result(%{room: %{game_result: {:winner, _winner_id}}} = assigns) do
    ~H"""
    <% {:winner, winner_id} = @room.game_result %>
    <div class="caissa-banner caissa-result" data-tone="success">
      <.icon name="trophy" />
      <%= if winner_id == @player_id do %>
        あなたの勝利です！
      <% else %>
        {player_name(@room, winner_id)} さんの勝利！
      <% end %>
    </div>
    """
  end

  defp result(%{room: %{game_result: :draw}} = assigns) do
    ~H"""
    <div class="caissa-banner caissa-result"><.icon name="scale" /> 引き分けです！</div>
    """
  end

  defp result(%{room: %{game_result: {:finished, %{rankings: _rankings}}}} = assigns) do
    ~H"""
    <% {:finished, %{rankings: rankings}} = @room.game_result %>
    <ol id="game-rankings" class="caissa-rankings" data-tone="success">
      <li :for={{rank, ids} <- ranked_groups(rankings)} class={rank == 1 && "caissa-first"}>
        <span>{rank}位</span>
        <span>{Enum.map_join(ids, "、", &player_name(@room, &1))}</span>
        <span :if={@player_id in ids} class="caissa-tag caissa-solid">あなた</span>
      </li>
    </ol>
    """
  end

  defp result(assigns) do
    ~H"""
    <div id="game-aborted" class="caissa-banner caissa-result">
      <.icon name="no-symbol" /> 対局は中断されました
    </div>
    """
  end

  attr :room, :map, required: true
  attr :index, :integer, required: true
  attr :player, :map, required: true, doc: "nil while the seat is empty"
  attr :viewer_id, :string, required: true

  defp seat(assigns) do
    assigns =
      assign(assigns,
        seat: GamePresentation.seat(assigns.room.game_module, assigns.index),
        turn?: assigns.player != nil and my_turn?(assigns.room, assigns.player.id)
      )

    ~H"""
    <div id={"player-slot-#{@index + 1}"} class={@turn? && "caissa-active"}>
      <span class="caissa-seat" data-caissa-game={@room.game_metadata.id}>
        <span class={@seat.class}>{@seat.symbol}</span>
      </span>
      <div class="caissa-player">
        <p :if={@player}>
          <strong>{@player.name}</strong>
          <span :if={@player.id == @viewer_id} class="caissa-tag caissa-solid">あなた</span>
          <span :if={@player.bot?} class="caissa-tag">ボット</span>
          <span
            :if={@player.presence != :connected}
            id={"player-presence-#{@index + 1}"}
            class="caissa-tag"
            data-tone="warning"
          >
            {presence_label(@player.presence)}
          </span>
        </p>
        <p :if={!@player}><em>参加待ち…</em></p>
        <small>{@seat.label}</small>
      </div>
      <span :if={@turn?} class="caissa-tag caissa-solid">手番</span>
      <button
        :if={
          @player && @player.bot? && @player.presence != :left && can_change_bots?(@room, @viewer_id)
        }
        id={"remove-bot-#{@index + 1}"}
        type="button"
        phx-click="remove_bot"
        phx-value-bot-id={@player.id}
        aria-label={"#{@player.name} を外す"}
        class="caissa-icon-button"
      >
        <.icon name="x-mark" />
      </button>
    </div>
    """
  end
end

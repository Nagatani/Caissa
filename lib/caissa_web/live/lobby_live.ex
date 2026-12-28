defmodule CaissaWeb.LobbyLive do
  use CaissaWeb, :live_view

  alias Caissa.Games
  alias Caissa.Room.Manager
  alias CaissaWeb.Mount
  alias CaissaWeb.RoomCreation
  alias CaissaWeb.Seat

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Manager.subscribe_lobby()
    end

    games = Games.list_game_metadata()
    default_game_id = Games.metadata(Games.default_game()).id
    rooms = Manager.list_rooms()

    form =
      to_form(
        %{"player_name" => "", "game_id" => default_game_id},
        as: :lobby
      )

    {:ok,
     socket
     |> assign(:page_title, "ロビー")
     |> assign(:form, form)
     |> assign(:player_name, "")
     |> assign(:game_options, game_options())
     |> assign(:games_metadata, games)
     |> assign(:room_ids, MapSet.new(rooms, & &1.room_id))
     |> stream_configure(:rooms, dom_id: &"room-#{&1.room_id}")
     |> stream(:rooms, rooms)}
  end

  defp game_options do
    for game_module <- Games.list_games() do
      %{id: id, name: name} = Games.metadata(game_module)

      case Games.player_bounds(game_module) do
        {count, count} -> {"#{name} - #{count}人", id}
        {min, max} -> {"#{name} - #{min}〜#{max}人", id}
      end
    end
  end

  @impl true
  def handle_event("validate", %{"lobby" => params}, socket) do
    player_name = Map.get(params, "player_name", "")

    {:noreply,
     socket
     |> assign(:player_name, player_name)
     |> assign(:form, to_form(params, as: :lobby))}
  end

  @impl true
  def handle_event("create_room", %{"lobby" => params}, socket) do
    game_id = Map.get(params, "game_id", Games.metadata(Games.default_game()).id)
    player_name = Seat.resolve_name(Map.get(params, "player_name", ""))

    case RoomCreation.create(socket.assigns.client_ip, game_id) do
      {:ok, room_id} ->
        {:noreply,
         push_navigate(socket,
           to: Mount.room_path(socket.assigns.caissa, room_id, %{name: player_name})
         )}

      {:error, :max_rooms_reached} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "現在ルーム数が上限に達しています。しばらく待ってから再度お試しください。"
         )}

      {:error, reason} when reason in [:rate_limit_exceeded, :max_rooms_per_owner_reached] ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "同じ接続元から作成できるルーム数の上限に達しました。しばらく待ってから再度お試しください。"
         )}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "ルームの作成に失敗しました: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_event("join_room", %{"room-id" => room_id}, socket) do
    player_name = Seat.resolve_name(socket.assigns.player_name)

    {:noreply,
     push_navigate(socket,
       to: Mount.room_path(socket.assigns.caissa, room_id, %{name: player_name})
     )}
  end

  # Apply the change from the message itself; asking every room again on each update would
  # cost (viewers x rooms) calls
  @impl true
  def handle_info({:room_updated, %{room_id: room_id} = room}, socket) do
    if MapSet.member?(socket.assigns.room_ids, room_id) do
      {:noreply, stream_insert(socket, :rooms, room)}
    else
      {:noreply,
       socket
       |> assign(:room_ids, MapSet.put(socket.assigns.room_ids, room_id))
       |> stream_insert(:rooms, room, at: 0)}
    end
  end

  @impl true
  def handle_info({:room_closed, room_id}, socket) do
    {:noreply,
     socket
     |> assign(:room_ids, MapSet.delete(socket.assigns.room_ids, room_id))
     |> stream_delete_by_dom_id(:rooms, "room-#{room_id}")}
  end

  defp status_badge_classes(:waiting),
    do: "bg-amber-500/15 text-amber-700 dark:text-amber-300 ring-amber-500/30"

  defp status_badge_classes(:playing),
    do: "bg-emerald-500/15 text-emerald-700 dark:text-emerald-300 ring-emerald-500/30"

  defp status_badge_classes(:finished),
    do: "bg-slate-500/15 text-slate-600 dark:text-slate-300 ring-slate-500/30"

  defp status_label(:waiting), do: "待機中"
  defp status_label(:playing), do: "対戦中"
  defp status_label(:finished), do: "終了"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} caissa={@caissa}>
      <div class="space-y-8">
        <%!-- Hero Header --%>
        <section class="relative overflow-hidden rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-6 sm:p-8 shadow-sm">
          <div class="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
            <div class="space-y-1.5">
              <div class="inline-flex items-center gap-2 px-2.5 py-1 rounded-full text-xs font-semibold bg-indigo-500/10 text-indigo-700 dark:text-indigo-300 ring-1 ring-inset ring-indigo-500/20">
                <span class="size-1.5 rounded-full bg-indigo-500 animate-pulse"></span>
                1 Room = 1 BEAM Process
              </div>
              <h1 class="text-2xl sm:text-3xl font-bold tracking-tight text-slate-900 dark:text-white">
                対戦ロビー
              </h1>
              <p class="text-sm text-slate-600 dark:text-slate-400 max-w-xl">
                新しいルームを作成するか、稼働中のルームへ参加してリアルタイム対戦を始めましょう。URLを別タブで開くだけで、すぐに対戦できます。
              </p>
            </div>
            <div class="flex items-center gap-3 self-start sm:self-center">
              <div class="px-4 py-2.5 rounded-xl bg-slate-100 dark:bg-slate-800/80 border border-slate-200 dark:border-slate-700/80 text-center">
                <div class="text-xs font-medium text-slate-500 dark:text-slate-400">
                  稼働中ルーム
                </div>
                <div
                  id="active-rooms-count"
                  class="text-2xl font-bold text-slate-900 dark:text-white tabular-nums"
                >
                  {MapSet.size(@room_ids)}
                </div>
              </div>
            </div>
          </div>
        </section>

        <%!-- Main Grid: Create Room + Active Rooms --%>
        <div class="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
          <%!-- Create Room Card --%>
          <section class="lg:col-span-5 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-6 shadow-sm">
            <div class="flex items-center gap-2.5 mb-5">
              <div class="size-8 rounded-lg bg-indigo-500/10 text-indigo-600 dark:text-indigo-400 flex items-center justify-center">
                <.icon name="hero-plus-circle" class="size-5" />
              </div>
              <h2 class="text-lg font-semibold text-slate-900 dark:text-white">
                新規ルームを作成
              </h2>
            </div>

            <.form
              for={@form}
              id="create-room-form"
              phx-change="validate"
              phx-submit="create_room"
              class="space-y-4"
            >
              <div>
                <label
                  for="lobby_player_name"
                  class="block text-sm font-medium text-slate-700 dark:text-slate-300 mb-1.5"
                >
                  プレイヤー名 <span class="text-xs font-normal text-slate-400">(未入力で自動生成)</span>
                </label>
                <.input
                  field={@form[:player_name]}
                  type="text"
                  placeholder="例: Alice（空欄ならランダム生成）"
                  maxlength="24"
                  class="w-full rounded-xl border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3.5 py-2.5 text-sm text-slate-900 dark:text-white placeholder:text-slate-400 focus:border-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/20 transition"
                />
              </div>

              <div>
                <label
                  for="lobby_game_id"
                  class="block text-sm font-medium text-slate-700 dark:text-slate-300 mb-1.5"
                >
                  ゲーム種別
                </label>
                <.input
                  field={@form[:game_id]}
                  type="select"
                  options={@game_options}
                  class="w-full rounded-xl border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3.5 py-2.5 text-sm text-slate-900 dark:text-white focus:border-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/20 transition"
                />
              </div>

              <button
                id="create-room-submit"
                type="submit"
                class="w-full inline-flex items-center justify-center gap-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 active:scale-[0.99] px-4 py-3 text-sm font-semibold text-white shadow-sm shadow-indigo-600/25 transition cursor-pointer"
              >
                <.icon name="hero-play-solid" class="size-4" />
                <span>ルームを作成して入室</span>
              </button>
            </.form>
          </section>

          <%!-- Active Rooms Stream --%>
          <section class="lg:col-span-7 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/80 p-6 shadow-sm">
            <div class="flex items-center justify-between mb-5">
              <div class="flex items-center gap-2.5">
                <div class="size-8 rounded-lg bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 flex items-center justify-center">
                  <.icon name="hero-signal" class="size-5" />
                </div>
                <h2 class="text-lg font-semibold text-slate-900 dark:text-white">
                  稼働中のルーム一覧
                </h2>
              </div>
              <span class="text-xs text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                <span class="size-2 rounded-full bg-emerald-500 animate-pulse"></span> リアルタイム同期
              </span>
            </div>

            <div id="rooms-list" phx-update="stream" class="space-y-3">
              <div
                id="rooms-empty-state"
                class="hidden only:flex flex-col items-center justify-center rounded-xl border border-dashed border-slate-300 dark:border-slate-700 py-12 px-4 text-center"
              >
                <div class="size-12 rounded-full bg-slate-100 dark:bg-slate-800 flex items-center justify-center text-slate-400 mb-3">
                  <.icon name="hero-puzzle-piece" class="size-6" />
                </div>
                <p class="text-sm font-medium text-slate-700 dark:text-slate-300">
                  現在稼働中のルームはありません
                </p>
                <p class="text-xs text-slate-500 dark:text-slate-400 mt-1">
                  左のフォームから最初の対戦ルームを作成してください
                </p>
              </div>

              <div
                :for={{dom_id, room} <- @streams.rooms}
                id={dom_id}
                class="group flex flex-col sm:flex-row sm:items-center justify-between gap-4 rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50/60 dark:bg-slate-950/60 hover:border-indigo-400/60 dark:hover:border-indigo-500/50 p-4 transition"
              >
                <div class="space-y-1.5 min-w-0">
                  <div class="flex items-center gap-2 flex-wrap">
                    <span class="font-mono text-sm font-bold tracking-wider text-slate-900 dark:text-white">
                      #{room.room_id}
                    </span>
                    <span class={[
                      "inline-flex items-center px-2 py-0.5 rounded-full text-xs font-medium ring-1 ring-inset",
                      status_badge_classes(room.status)
                    ]}>
                      {status_label(room.status)}
                    </span>
                    <span class="text-xs font-medium text-slate-500 dark:text-slate-400">
                      {room.game_metadata.name}
                    </span>
                  </div>

                  <div class="flex items-center gap-3 text-xs text-slate-600 dark:text-slate-400">
                    <span class="inline-flex items-center gap-1">
                      <.icon name="hero-users" class="size-3.5" />
                      {length(room.players)} / {room.max_players}
                    </span>
                    <%= if room.players != [] do %>
                      <span class="truncate">
                        {Enum.map_join(room.players, "、", & &1.name)}
                      </span>
                    <% else %>
                      <span class="italic text-slate-400">プレイヤー待機中</span>
                    <% end %>
                  </div>
                </div>

                <div class="shrink-0">
                  <button
                    id={"join-room-#{room.room_id}"}
                    type="button"
                    phx-click="join_room"
                    phx-value-room-id={room.room_id}
                    class={[
                      "inline-flex items-center gap-1.5 rounded-lg px-3.5 py-2 text-xs font-semibold transition cursor-pointer",
                      if(room.status == :waiting,
                        do: "bg-indigo-600 hover:bg-indigo-500 text-white shadow-sm",
                        else:
                          "bg-slate-200 hover:bg-slate-300 dark:bg-slate-800 dark:hover:bg-slate-700 text-slate-800 dark:text-slate-200"
                      )
                    ]}
                  >
                    <%= if room.status == :waiting do %>
                      <.icon name="hero-arrow-right-end-on-rectangle" class="size-4" />
                      <span>参加する</span>
                    <% else %>
                      <.icon name="hero-eye" class="size-4" />
                      <span>観戦する</span>
                    <% end %>
                  </button>
                </div>
              </div>
            </div>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end
end

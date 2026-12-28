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

  defp status_tone(:waiting), do: "warning"
  defp status_tone(:playing), do: "success"
  defp status_tone(:finished), do: nil

  defp status_label(:waiting), do: "待機中"
  defp status_label(:playing), do: "対戦中"
  defp status_label(:finished), do: "終了"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} caissa={@caissa}>
      <div class="caissa-stack">
        <section class="caissa-card caissa-hero">
          <div>
            <span class="caissa-badge" data-tone="accent">
              <span class="caissa-dot"></span> 1 Room = 1 BEAM Process
            </span>
            <h1>対戦ロビー</h1>
            <p>
              新しいルームを作成するか、稼働中のルームへ参加してリアルタイム対戦を始めましょう。URLを別タブで開くだけで、すぐに対戦できます。
            </p>
          </div>
          <div class="caissa-count">
            稼働中ルーム <strong id="active-rooms-count">{MapSet.size(@room_ids)}</strong>
          </div>
        </section>

        <div class="caissa-columns caissa-lobby">
          <section class="caissa-card">
            <div class="caissa-card-title" data-tone="accent">
              <.icon name="plus-circle" />
              <h2>新規ルームを作成</h2>
            </div>

            <.form
              for={@form}
              id="create-room-form"
              phx-change="validate"
              phx-submit="create_room"
              class="caissa-form"
            >
              <.input
                field={@form[:player_name]}
                label="プレイヤー名"
                hint="未入力で自動生成"
                placeholder="例: Alice（空欄ならランダム生成）"
                maxlength="24"
              />
              <.input field={@form[:game_id]} label="ゲーム種別" options={@game_options} />

              <button
                id="create-room-submit"
                type="submit"
                class="caissa-button caissa-primary caissa-wide"
              >
                <.icon name="play" /> ルームを作成して入室
              </button>
            </.form>
          </section>

          <section class="caissa-card">
            <div class="caissa-card-title" data-tone="success">
              <.icon name="signal" />
              <h2>稼働中のルーム一覧</h2>
              <small><span class="caissa-dot"></span> リアルタイム同期</small>
            </div>

            <div id="rooms-list" phx-update="stream" class="caissa-rooms">
              <div id="rooms-empty-state" class="caissa-notice">
                <.icon name="puzzle-piece" />
                <strong>現在稼働中のルームはありません</strong> 「新規ルームを作成」から最初の対戦ルームを作成してください
              </div>

              <div :for={{dom_id, room} <- @streams.rooms} id={dom_id} class="caissa-room">
                <div>
                  <p>
                    <span class="caissa-room-id">#{room.room_id}</span>
                    <span class="caissa-badge" data-tone={status_tone(room.status)}>
                      {status_label(room.status)}
                    </span>
                    <span>{room.game_metadata.name}</span>
                  </p>
                  <p>
                    <.icon name="users" />
                    <span>{length(room.players)}&nbsp;/&nbsp;{room.max_players}</span>
                    <span>
                      {if(room.players == [],
                        do: "プレイヤー待機中",
                        else: Enum.map_join(room.players, "、", & &1.name)
                      )}
                    </span>
                  </p>
                </div>

                <button
                  id={"join-room-#{room.room_id}"}
                  type="button"
                  phx-click="join_room"
                  phx-value-room-id={room.room_id}
                  class={["caissa-button", room.status == :waiting && "caissa-primary"]}
                >
                  <%= if room.status == :waiting do %>
                    <.icon name="arrow-right-end-on-rectangle" /> 参加する
                  <% else %>
                    <.icon name="eye" /> 観戦する
                  <% end %>
                </button>
              </div>
            </div>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end
end

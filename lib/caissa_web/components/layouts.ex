defmodule CaissaWeb.Layouts do
  @moduledoc false
  # The header around the pages, unless the app brings its own layout

  use CaissaWeb, :html

  alias CaissaWeb.Mount
  alias CaissaWeb.Stylesheet

  attr :flash, :map, required: true
  attr :caissa, :map, required: true, doc: "how Caissa was mounted, see CaissaWeb.Mount"

  attr :game_module, :atom, default: nil, doc: "the game whose styles are needed"

  slot :inner_block, required: true

  def app(%{caissa: %{layout?: true}} = assigns) do
    ~H"""
    <div class="caissa">
      <Stylesheet.links caissa={@caissa} game_module={@game_module} />
      <div class="caissa-content">{render_slot(@inner_block)}</div>
    </div>
    """
  end

  def app(assigns) do
    ~H"""
    <div class="caissa caissa-app">
      <Stylesheet.links caissa={@caissa} game_module={@game_module} />
      <header class="caissa-header">
        <div>
          <.link navigate={Mount.lobby_path(@caissa)} class="caissa-brand">
            <span class="caissa-logo"><.icon name="squares-2x2" /></span>
            <span>
              <strong>{@caissa.title || "Caissa"}</strong>
              <small :if={!@caissa.title}>BEAM Board Game Engine</small>
            </span>
          </.link>

          <nav>
            <.link navigate={Mount.lobby_path(@caissa)} class="caissa-nav-link">
              <.icon name="home" /> ロビー
            </.link>
            <.theme_toggle />
          </nav>
        </div>
      </header>

      <main class="caissa-main">
        <div class="caissa-content">{render_slot(@inner_block)}</div>
      </main>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} class="caissa-flashes" aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="arrow-path" class="caissa-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="arrow-path" class="caissa-spin" />
      </.flash>
    </div>
    """
  end

  # The script in <head> of the app, which mix phx.new creates, applies the theme before the
  # page is shown. Without it the browser setting is followed and the toggle is hidden
  defp theme_toggle(assigns) do
    ~H"""
    <div class="caissa-theme" role="group" aria-label="配色">
      <button
        :for={
          {theme, icon, label} <- [
            {"system", "computer-desktop", "端末の設定に合わせる"},
            {"light", "sun", "ライト"},
            {"dark", "moon", "ダーク"}
          ]
        }
        type="button"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme={theme}
        aria-label={label}
        title={label}
      >
        <.icon name={icon} />
      </button>
    </div>
    """
  end
end

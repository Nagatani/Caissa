defmodule CaissaWeb.CoreComponents do
  @moduledoc """
  Components shared by the pages of Caissa and available in boards. They are styled by
  `lib/caissa_web/stylesheet.css`, in plain CSS.
  """

  use Phoenix.Component
  use Gettext, backend: CaissaWeb.Gettext

  alias CaissaWeb.Icon
  alias Phoenix.LiveView.JS

  @doc """
  Renders an icon as inline SVG, as tall as the text around it.

      <.icon name="trophy" />
  """
  attr :name, :string, required: true, values: Icon.names()
  attr :class, :any, default: nil

  def icon(assigns) do
    {kind, path} = Icon.fetch!(assigns.name)
    assigns = assign(assigns, kind: kind, path: path)

    ~H"""
    <svg
      class={["caissa-icon", @class]}
      viewBox={if(@kind == :micro, do: "0 0 16 16", else: "0 0 24 24")}
      fill={if(@kind == :outline, do: "none", else: "currentColor")}
      stroke={@kind == :outline && "currentColor"}
      aria-hidden="true"
    >
      <path d={@path} fill-rule="evenodd" clip-rule="evenodd" />
    </svg>
    """
  end

  @doc """
  Renders a text input or, with `options`, a select.

      <.input field={@form[:player_name]} label="Name" maxlength="24" />
  """
  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :hint, :string, default: nil
  attr :options, :list, default: nil
  attr :rest, :global, include: ~w(placeholder maxlength required autocomplete)

  def input(assigns) do
    ~H"""
    <div class="caissa-field">
      <label for={@field.id}>{@label} <small :if={@hint}>({@hint})</small></label>
      <select :if={@options} id={@field.id} name={@field.name} {@rest}>
        {Phoenix.HTML.Form.options_for_select(@options, @field.value)}
      </select>
      <input
        :if={!@options}
        type="text"
        id={@field.id}
        name={@field.name}
        value={Phoenix.HTML.Form.normalize_value("text", @field.value)}
        {@rest}
      />
    </div>
    """
  end

  @doc """
  Renders flash notices.

      <.flash kind={:info} flash={@flash} />
      <.flash id="offline" kind={:error} title="Offline" hidden>Reconnecting</.flash>
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="caissa-flash"
      data-tone={if(@kind == :error, do: "danger", else: "info")}
      {@rest}
    >
      <.icon name={if(@kind == :error, do: "exclamation-circle", else: "information-circle")} />
      <div>
        <strong :if={@title}>{@title}</strong>
        <p>{msg}</p>
      </div>
      <button type="button" aria-label={gettext("close")}><.icon name="x-mark" /></button>
    </div>
    """
  end

  @doc "Shows an element that is hidden. It fades in with the CSS of the element."
  def show(js \\ %JS{}, selector), do: JS.show(js, to: selector, display: "flex")

  @doc "Hides an element after fading it out."
  def hide(js \\ %JS{}, selector) do
    JS.hide(js, to: selector, time: 200, transition: "caissa-leaving")
  end
end

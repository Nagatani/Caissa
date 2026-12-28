defmodule CaissaWeb.TestLayouts do
  @moduledoc false

  use Phoenix.Component

  def games(assigns) do
    ~H"""
    <div id="own-layout">{Phoenix.Flash.get(@flash, :error)}{@inner_content}</div>
    """
  end
end

defmodule CaissaWeb.PageController do
  use CaissaWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end

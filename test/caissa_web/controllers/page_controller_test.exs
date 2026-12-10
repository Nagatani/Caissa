defmodule CaissaWeb.PageControllerTest do
  use CaissaWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Caissa"
  end
end

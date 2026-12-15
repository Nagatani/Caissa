defmodule CaissaWeb.HealthControllerTest do
  use CaissaWeb.ConnCase, async: true

  test "GET /health returns 200 OK", %{conn: conn} do
    conn = get(conn, ~p"/health")
    assert %{"status" => "ok"} = json_response(conn, 200)
  end
end

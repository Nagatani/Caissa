defmodule CaissaServer.HealthControllerTest do
  use CaissaServer.ConnCase, async: true

  test "GET /health returns 200 OK", %{conn: conn} do
    conn = get(conn, "/health")
    assert %{"status" => "ok"} = json_response(conn, 200)
  end
end

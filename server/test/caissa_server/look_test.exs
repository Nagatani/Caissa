defmodule CaissaServer.LookTest do
  use CaissaServer.ConnCase, async: true

  test "every page has the settings for the theme and the sounds", %{conn: conn} do
    page = conn |> get("/") |> html_response(200) |> LazyHTML.from_document()

    for selector <- [
          "button[popovertarget=look]",
          "#look[popover] #look-theme",
          "#look #look-mode",
          "#look #look-sound",
          "link[rel=stylesheet][href^='/assets/js/app.css']"
        ] do
      assert Enum.count(LazyHTML.query(page, selector)) == 1, "missing #{selector}"
    end
  end
end

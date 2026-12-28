defmodule CaissaWeb.Stylesheet do
  @moduledoc false
  # Serves the CSS of Caissa and of the boards, below the path Caissa is mounted at. The app
  # needs no CSS tools for it, and nothing to configure

  use Phoenix.Component

  @behaviour Plug

  import Plug.Conn

  alias Caissa.Games
  alias CaissaWeb.GamePresentation

  @css_file Path.join(__DIR__, "stylesheet.css")
  @external_resource @css_file
  @css File.read!(@css_file)

  attr :caissa, :map, required: true
  attr :game_module, :atom, default: nil

  @doc "Loads the shared styles, and those of a game."
  def links(assigns) do
    ~H"""
    <link rel="stylesheet" href={href(@caissa, "caissa.css", shared())} data-caissa-shared />
    <link
      :if={css = @game_module && game_css(@game_module)}
      rel="stylesheet"
      href={href(@caissa, "games/#{Games.metadata(@game_module).id}.css", css)}
    />
    """
  end

  defp href(%{base: base}, file, css), do: "#{base}/caissa-css/#{file}?v=#{version(css)}"

  defp version(css), do: css |> :erlang.md5() |> Base.encode16(case: :lower)

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn = fetch_query_params(conn)

    case css(conn.path_params["path"]) do
      nil ->
        send_resp(conn, 404, "Not Found")

      css ->
        conn
        |> put_resp_content_type("text/css")
        |> put_resp_header("cache-control", cache_control(conn.query_params["v"] == version(css)))
        |> send_resp(200, css)
    end
  end

  # An old version is never stored under the address of the new one, for example while
  # several releases are running
  defp cache_control(true), do: "public, max-age=31536000, immutable"
  defp cache_control(false), do: "no-cache"

  defp css(["caissa.css"]), do: shared()

  defp css(["games", file]) do
    case Games.fetch_module(Path.rootname(file, ".css")) do
      {:ok, game_module} -> game_css(game_module)
      {:error, :unknown_game} -> nil
    end
  end

  defp css(_path), do: nil

  defp shared, do: @css

  defp keyframes, do: ~r/@keyframes\s+[\w-]+\s*(\{(?:[^{}]|(?1))*\})/

  # Nested below the board, so its class names cannot affect the rest of the page. @scope
  # would do the same, but not in Safari before 26.4. Animations cannot be nested
  defp game_css(game_module) do
    if css = GamePresentation.css(game_module) do
      keyframes = Enum.map_join(Regex.scan(keyframes(), css), "\n", &hd/1)
      rules = String.replace(css, keyframes(), "")

      ~s(#{keyframes}\n:where([data-caissa-game="#{Games.metadata(game_module).id}"]\) {\n#{rules}\n}\n)
    end
  end
end

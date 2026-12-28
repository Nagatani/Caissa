defmodule CaissaServer.Layouts do
  @moduledoc "The HTML skeleton around the pages of Caissa."

  use Phoenix.Component

  use Phoenix.VerifiedRoutes,
    endpoint: CaissaServer.Endpoint,
    router: CaissaServer.Router,
    statics: ~w(assets)

  import Phoenix.Controller, only: [get_csrf_token: 0]

  embed_templates "layouts/*"
end

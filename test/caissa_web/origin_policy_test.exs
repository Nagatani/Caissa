defmodule CaissaWeb.OriginPolicyTest do
  use ExUnit.Case, async: false

  alias CaissaWeb.OriginPolicy

  setup do
    original = Application.get_env(:caissa, :allowed_origins)
    on_exit(fn -> Application.put_env(:caissa, :allowed_origins, original) end)
    :ok
  end

  defp allowed?(uri), do: OriginPolicy.check_socket_origin?(uri, CaissaWeb.TestEndpoint)

  describe "check_socket_origin?/2" do
    test "defaults to same-origin only when allowed_origins is empty" do
      Application.put_env(:caissa, :allowed_origins, [])

      endpoint_uri = CaissaWeb.TestEndpoint.struct_url()
      assert allowed?(endpoint_uri)
      refute allowed?(URI.parse("https://evil.example.com"))
    end

    test "allows exact whitelisted origins and normalizes default ports" do
      Application.put_env(:caissa, :allowed_origins, [
        "https://play.example.com",
        "http://localhost:5173"
      ])

      assert allowed?(URI.parse("https://play.example.com"))
      assert allowed?(URI.parse("https://play.example.com:443"))
      assert allowed?(URI.parse("http://localhost:5173"))

      refute allowed?(URI.parse("http://play.example.com"))
      refute allowed?(URI.parse("http://localhost:3000"))
      refute allowed?(URI.parse("https://other.example.com"))
    end

    test "supports wildcard subdomain rules without allowing suffix spoofing" do
      Application.put_env(:caissa, :allowed_origins, ["https://*.example.com"])

      assert allowed?(URI.parse("https://app.example.com"))
      assert allowed?(URI.parse("https://sub.app.example.com"))

      refute allowed?(URI.parse("https://example.com"))
      refute allowed?(URI.parse("https://evil-example.com"))
      refute allowed?(URI.parse("http://app.example.com"))
    end

    test "supports host-only whitelist rules" do
      Application.put_env(:caissa, :allowed_origins, ["trusted.example.com"])

      assert allowed?(URI.parse("https://trusted.example.com"))
      assert allowed?(URI.parse("http://trusted.example.com:8080"))
      refute allowed?(URI.parse("https://untrusted.example.com"))
    end

    test "allows any origin when configured with :any" do
      Application.put_env(:caissa, :allowed_origins, :any)

      assert allowed?(URI.parse("https://anywhere.example.com"))
    end
  end
end

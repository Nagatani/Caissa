defmodule CaissaWeb.OriginPolicyTest do
  use ExUnit.Case, async: false

  alias CaissaWeb.OriginPolicy

  setup do
    original = Application.get_env(:caissa, :allowed_origins)
    on_exit(fn -> Application.put_env(:caissa, :allowed_origins, original) end)
    :ok
  end

  describe "check_socket_origin?/1" do
    test "defaults to same-origin only when allowed_origins is empty" do
      Application.put_env(:caissa, :allowed_origins, [])

      endpoint_uri = CaissaWeb.Endpoint.struct_url()
      assert OriginPolicy.check_socket_origin?(endpoint_uri)
      refute OriginPolicy.check_socket_origin?(URI.parse("https://evil.example.com"))
    end

    test "allows exact whitelisted origins and normalizes default ports" do
      Application.put_env(:caissa, :allowed_origins, [
        "https://play.example.com",
        "http://localhost:5173"
      ])

      assert OriginPolicy.check_socket_origin?(URI.parse("https://play.example.com"))
      assert OriginPolicy.check_socket_origin?(URI.parse("https://play.example.com:443"))
      assert OriginPolicy.check_socket_origin?(URI.parse("http://localhost:5173"))

      refute OriginPolicy.check_socket_origin?(URI.parse("http://play.example.com"))
      refute OriginPolicy.check_socket_origin?(URI.parse("http://localhost:3000"))
      refute OriginPolicy.check_socket_origin?(URI.parse("https://other.example.com"))
    end

    test "supports wildcard subdomain rules without allowing suffix spoofing" do
      Application.put_env(:caissa, :allowed_origins, ["https://*.example.com"])

      assert OriginPolicy.check_socket_origin?(URI.parse("https://app.example.com"))
      assert OriginPolicy.check_socket_origin?(URI.parse("https://sub.app.example.com"))

      refute OriginPolicy.check_socket_origin?(URI.parse("https://example.com"))
      refute OriginPolicy.check_socket_origin?(URI.parse("https://evil-example.com"))
      refute OriginPolicy.check_socket_origin?(URI.parse("http://app.example.com"))
    end

    test "supports host-only whitelist rules" do
      Application.put_env(:caissa, :allowed_origins, ["trusted.example.com"])

      assert OriginPolicy.check_socket_origin?(URI.parse("https://trusted.example.com"))
      assert OriginPolicy.check_socket_origin?(URI.parse("http://trusted.example.com:8080"))
      refute OriginPolicy.check_socket_origin?(URI.parse("https://untrusted.example.com"))
    end

    test "allows any origin when configured with :any" do
      Application.put_env(:caissa, :allowed_origins, :any)

      assert OriginPolicy.check_socket_origin?(URI.parse("https://anywhere.example.com"))
    end
  end

  describe "parse_env/1" do
    test "parses comma-separated allowlist, wildcard, and blank values" do
      assert OriginPolicy.parse_env(nil) == nil
      assert OriginPolicy.parse_env("   ") == nil
      assert OriginPolicy.parse_env("*") == :any

      assert OriginPolicy.parse_env("https://a.example.com, https://*.b.example.com ") == [
               "https://a.example.com",
               "https://*.b.example.com"
             ]
    end
  end
end

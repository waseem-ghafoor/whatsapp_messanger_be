require "test_helper"

module Webhooks
  class UrlValidatorTest < ActiveSupport::TestCase
    test "https public URL is safe" do
      Resolv.stubs(:getaddresses).returns([ "93.184.216.34" ])
      assert UrlValidator.safe?("https://example.com/webhook")
    end

    test "http URL is not safe outside development env" do
      assert_not UrlValidator.safe?("http://example.com/webhook")
    end

    test "private IP 10.x.x.x is blocked" do
      Resolv.stubs(:getaddresses).returns([ "10.0.0.1" ])
      assert_not UrlValidator.safe?("https://internal.example.com/hook")
    end

    test "private IP 192.168.x.x is blocked" do
      Resolv.stubs(:getaddresses).returns([ "192.168.1.1" ])
      assert_not UrlValidator.safe?("https://router.local/hook")
    end

    test "link-local metadata address is blocked" do
      Resolv.stubs(:getaddresses).returns([ "169.254.169.254" ])
      assert_not UrlValidator.safe?("https://metadata.google.internal/hook")
    end

    test "unresolvable host returns false" do
      Resolv.stubs(:getaddresses).returns([])
      assert_not UrlValidator.safe?("https://nonexistent.invalid/hook")
    end

    test "invalid URL returns false" do
      assert_not UrlValidator.safe?("not a url")
    end
  end
end

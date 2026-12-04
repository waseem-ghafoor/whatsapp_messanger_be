# frozen_string_literal: true

require "test_helper"

# WA-008: Security matrix — SSRF and DNS-rebinding protection.
module Security; end

class Security::SsrfDnsRebindingTest < ActionDispatch::IntegrationTest
  # ── UrlValidator unit checks ────────────────────────────────────────────────

  test "private IPv4 addresses are rejected" do
    %w[10.0.0.1 172.16.0.1 192.168.1.1 127.0.0.1].each do |ip|
      Resolv.stubs(:getaddresses).returns([ ip ])
      refute Webhooks::UrlValidator.safe?("https://example.com"),
             "#{ip} must be rejected"
    end
  ensure
    Resolv.unstub(:getaddresses)
  end

  test "link-local metadata address is rejected" do
    Resolv.stubs(:getaddresses).returns([ "169.254.169.254" ])
    refute Webhooks::UrlValidator.safe?("https://example.com"),
           "metadata IP 169.254.169.254 must be rejected"
  ensure
    Resolv.unstub(:getaddresses)
  end

  test "hostname that resolves to no addresses is rejected" do
    Resolv.stubs(:getaddresses).returns([])
    refute Webhooks::UrlValidator.safe?("https://nonexistent.example.com")
  ensure
    Resolv.unstub(:getaddresses)
  end

  test "public IP is accepted and stored in safe_addresses" do
    Resolv.stubs(:getaddresses).returns([ "93.184.216.34" ])
    v = Webhooks::UrlValidator.new("https://example.com")
    assert v.safe?
    assert_includes v.safe_addresses, "93.184.216.34"
  ensure
    Resolv.unstub(:getaddresses)
  end

  # DNS-rebinding: a hostname that resolves to a public IP during validation
  # but to a private IP when the HTTP client does its own lookup must be
  # rejected at delivery time — the validator is called fresh in DeliverJob.
  test "DNS rebinding scenario: safe_addresses excludes private IPs even when mixed" do
    Resolv.stubs(:getaddresses).returns([ "93.184.216.34", "10.0.0.1" ])
    v = Webhooks::UrlValidator.new("https://example.com")
    assert v.safe?
    assert_includes v.safe_addresses, "93.184.216.34"
    assert_not_includes v.safe_addresses, "10.0.0.1",
                        "private address must be excluded from safe_addresses"
  ensure
    Resolv.unstub(:getaddresses)
  end

  test "hostname resolving only to private IPs is rejected" do
    Resolv.stubs(:getaddresses).returns([ "10.0.0.1", "192.168.1.100" ])
    refute Webhooks::UrlValidator.safe?("https://internal.example.com")
  ensure
    Resolv.unstub(:getaddresses)
  end

  test "http scheme is rejected for non-localhost" do
    Resolv.stubs(:getaddresses).returns([ "93.184.216.34" ])
    refute Webhooks::UrlValidator.safe?("http://example.com")
  ensure
    Resolv.unstub(:getaddresses)
  end

  test "invalid URI is rejected" do
    refute Webhooks::UrlValidator.safe?("not a url at all")
  end
end

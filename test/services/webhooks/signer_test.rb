require "test_helper"

module Webhooks
  class SignerTest < ActiveSupport::TestCase
    SECRET = "whsec_test_secret"
    BODY   = '{"event":"message.received"}'

    test "sign produces a t= and v1= header" do
      header = Signer.sign(secret: SECRET, body: BODY, timestamp: 1_000_000)
      assert header.start_with?("t=1000000,v1=")
    end

    test "verify returns true for a valid signature" do
      ts     = Time.current.to_i
      header = Signer.sign(secret: SECRET, body: BODY, timestamp: ts)
      assert Signer.verify(secret: SECRET, body: BODY, header: header, tolerance: nil)
    end

    test "verify returns false for a tampered body" do
      ts     = Time.current.to_i
      header = Signer.sign(secret: SECRET, body: BODY, timestamp: ts)
      assert_not Signer.verify(secret: SECRET, body: BODY + "tampered", header: header, tolerance: nil)
    end

    test "verify rejects a signature older than tolerance" do
      old_ts = (Time.current - 600).to_i
      header = Signer.sign(secret: SECRET, body: BODY, timestamp: old_ts)
      assert_not Signer.verify(secret: SECRET, body: BODY, header: header, tolerance: 300)
    end

    test "verify returns false for a blank header" do
      assert_not Signer.verify(secret: SECRET, body: BODY, header: "", tolerance: nil)
    end
  end
end

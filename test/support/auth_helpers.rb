module AuthHelpers
  OWNER_RAW_TOKEN    = "pi_wa_test_ownertoken0000000000000000000000000000000000000"
  INTRUDER_RAW_TOKEN = "pi_wa_test_intrudertoken000000000000000000000000000000000"
  REVOKED_RAW_TOKEN  = "pi_wa_test_revokedtoken00000000000000000000000000000000000"
  EXPIRED_RAW_TOKEN  = "pi_wa_test_expiredtoken00000000000000000000000000000000000"
  SUSPENDED_APP_RAW_TOKEN = "pi_wa_test_suspendedtoken0000000000000000000000000000000000"
  READONLY_RAW_TOKEN = "pi_wa_test_readonlytoken00000000000000000000000000000000000"

  def api_token_headers(raw_token)
    { "Authorization" => "Bearer #{raw_token}" }
  end

  # Returns the devise_token_auth request headers for a fixture user.
  # Usage: get some_path, headers: auth_headers_for(users(:owner))
  def auth_headers_for(user)
    token = DeviseTokenAuth::TokenFactory.create
    user.tokens[token.client] = {
      token: token.token_hash,
      expiry: (Time.now + 2.weeks).to_i
    }
    user.save!(validate: false)

    {
      "access-token" => token.token,
      "client"       => token.client,
      "uid"          => user.uid
    }
  end
end

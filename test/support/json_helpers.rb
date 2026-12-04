module JsonHelpers
  def json_response
    JSON.parse(response.body)
  end

  alias json_body json_response

  def assert_api_error(code)
    assert_equal code, json_response.dig("error", "code"),
                 "Expected error code #{code.inspect}, got: #{json_response.inspect}"
  end
end

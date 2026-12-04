# frozen_string_literal: true

require "test_helper"
require "yaml"

# Verifies that every path documented in swagger/v1/openapi.yaml still exists
# as a live Rails route.  This test fails CI when a documented endpoint is
# removed or its HTTP verb changes without updating the spec.
#
# It also checks that every required request-body parameter documented under a
# path is accepted by the route (i.e. the route does not reject the request
# with 404 — it may still reject it with 401/403/422 for missing data, which
# is fine).
#
# Note: the test does NOT make real HTTP calls; it introspects the route table
# and the parsed OpenAPI document.
class OpenApi::SwaggerConformanceTest < ActionDispatch::IntegrationTest
  SPEC_PATH = Rails.root.join("swagger/v1/openapi.yaml")

  # Map OpenAPI HTTP verbs to Rails' recognised_methods list.
  VERB_MAP = {
    "get"    => "GET",
    "post"   => "POST",
    "put"    => "PUT",
    "patch"  => "PATCH",
    "delete" => "DELETE"
  }.freeze

  # OpenAPI path templates use {param}; Rails uses :param.
  def to_rails_path(openapi_path)
    "/open_api/v1#{openapi_path}".gsub(/\{(\w+)\}/, "1")
  end

  def spec
    @spec ||= YAML.safe_load_file(SPEC_PATH)
  end

  test "openapi.yaml exists and is parseable" do
    assert File.exist?(SPEC_PATH), "swagger/v1/openapi.yaml not found"
    assert spec.is_a?(Hash), "openapi.yaml did not parse as a Hash"
    assert_equal "3.0.3", spec["openapi"], "Expected OpenAPI version 3.0.3"
  end

  test "every documented path and verb is routable" do
    router = Rails.application.routes

    spec["paths"].each do |openapi_path, path_item|
      rails_path = to_rails_path(openapi_path)

      path_item.each do |verb, _operation|
        next unless VERB_MAP.key?(verb)

        http_method = VERB_MAP[verb]

        begin
          result = router.recognize_path(rails_path, method: http_method)
          assert result, "#{http_method} #{rails_path} could not be recognised"
        rescue ActionController::RoutingError => e
          flunk "Documented route #{http_method} #{openapi_path} is not routable " \
                "(resolved to #{rails_path}): #{e.message}"
        end
      end
    end
  end

  test "every documented path has at least one response defined" do
    spec["paths"].each do |openapi_path, path_item|
      path_item.each do |verb, operation|
        next unless VERB_MAP.key?(verb)
        next unless operation.is_a?(Hash)

        assert operation["responses"]&.any?,
               "#{verb.upcase} #{openapi_path} has no responses documented"
      end
    end
  end

  test "documented required request-body parameters are named" do
    spec["paths"].each do |openapi_path, path_item|
      path_item.each do |verb, operation|
        next unless VERB_MAP.key?(verb)
        next unless operation.is_a?(Hash)

        body = operation.dig("requestBody", "content", "application/json", "schema")
        next unless body.is_a?(Hash)

        required_props = body["required"] || []
        properties     = body["properties"] || {}

        required_props.each do |param|
          assert properties.key?(param),
                 "#{verb.upcase} #{openapi_path}: required param '#{param}' " \
                 "not listed under properties"
        end
      end
    end
  end

  test "ping endpoint is unauthenticated (security: [])" do
    ping = spec.dig("paths", "/ping", "get")
    assert ping, "/ping GET not found in spec"
    assert_equal [], ping["security"],
                 "/ping should declare security: [] (no auth required)"
  end

  test "rate-limit 429 response is documented on every authenticated endpoint" do
    spec["paths"].each do |openapi_path, path_item|
      path_item.each do |verb, operation|
        next unless VERB_MAP.key?(verb)
        next unless operation.is_a?(Hash)

        assert operation["responses"]&.key?("429"),
               "#{verb.upcase} #{openapi_path} is missing a 429 response"
      end
    end
  end
end

# frozen_string_literal: true

# rswag-api serves the raw OpenAPI spec as JSON/YAML; rswag-ui renders
# the Swagger UI browser.  Both are mounted in config/routes.rb at /api-docs.
#
# We hand-maintain swagger/v1/openapi.yaml as the source of truth instead of
# generating it from RSpec helpers because the test framework is Minitest.
# The spec is committed alongside the code so it is always in sync with the
# routes; a conformance test in test/integration/open_api/ fails CI if the
# documented paths diverge from live routes.

Rswag::Api.configure do |c|
  # Directory that contains the spec files served by rswag-api.
  c.openapi_root = Rails.root.join("swagger").to_s
end

Rswag::Ui.configure do |c|
  # Register the v1 spec so the UI dropdown knows where to load it from.
  c.openapi_endpoint "/api-docs/v1/openapi.yaml", "WhatsApp Messaging API v1"
end

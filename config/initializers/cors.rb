# The frontend calls this API from a different origin. ALLOW_CORS is a
# comma-separated list of allowed origins, e.g.
#   ALLOW_CORS=https://app.whatsappmessanger.com,https://www.whatsappmessanger.com
# Spaces and trailing slashes are ignored. Defaults to the Vite dev server.
#
# Auth is a token in response headers (no cookies); the client reads the
# devise_token_auth headers back, so they must be exposed.
Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins(*ENV.fetch("ALLOW_CORS", "http://localhost:5173")
      .split(",").map { |o| o.strip.delete_suffix("/") }.reject(&:empty?))

    resource "*",
      headers: :any,
      methods: %i[get post put patch delete options head],
      expose: %w[access-token client uid expiry token-type Authorization Content-Disposition],
      max_age: 86_400
  end
end

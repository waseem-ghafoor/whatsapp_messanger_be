require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module WhatsappmessangerBe
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # Under /api so the same proxy rule serves it. Only our own frontends may
    # open the socket.
    config.action_cable.mount_path = "/api/cable"
    config.action_cable.allowed_request_origins =
      [ ENV.fetch("ALLOW_CORS", "http://localhost:5173"), ENV["FRONTEND_URL"] ]
        .compact.flat_map { |v| v.split(",") }.map { |o| o.strip.delete_suffix("/") }.reject(&:empty?).uniq

    # Devise/Warden write to the session while devise_token_auth signs a user
    # in for each request, and api_only strips the session middleware — every
    # authenticated request would fail with DisabledSessionError. Auth itself
    # stays header-based (devise_token_auth signs in with store: false).
    config.session_store :cookie_store, key: "_whatsappmessanger_session"
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use config.session_store, config.session_options

    # UUID primary keys, matching users.id — so `t.references :user, type: :uuid` lines up.
    config.generators do |g|
      g.orm :active_record, primary_key_type: :uuid
    end
  end
end

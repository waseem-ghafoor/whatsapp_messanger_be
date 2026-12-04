module Messaging
  module Providers
    module Telegram
      class Credentials
        REQUIRED_KEYS = %w[bot_token].freeze

        attr_reader :bot_token, :webhook_secret

        def self.from_json(json_string)
          data = JSON.parse(json_string.to_s)
          new(data)
        rescue JSON::ParserError
          new({})
        end

        def initialize(attrs = {})
          @bot_token      = attrs["bot_token"].to_s.presence
          @webhook_secret = attrs["webhook_secret"].to_s.presence
        end

        def valid?
          REQUIRED_KEYS.all? { |k| send(k).present? }
        end

        def to_json(*)
          { bot_token: bot_token, webhook_secret: webhook_secret }.to_json
        end

        def inspect
          "#<Messaging::Providers::Telegram::Credentials [REDACTED]>"
        end
      end
    end
  end
end

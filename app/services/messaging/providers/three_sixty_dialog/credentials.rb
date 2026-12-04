module Messaging
  module Providers
    module ThreeSixtyDialog
      class Credentials
        REQUIRED_KEYS = %w[api_key phone_number_id].freeze

        attr_reader :api_key, :phone_number_id

        def self.from_json(json_string)
          data = JSON.parse(json_string.to_s)
          new(data)
        rescue JSON::ParserError
          new({})
        end

        def initialize(attrs = {})
          @api_key        = attrs["api_key"].to_s.presence
          @phone_number_id = attrs["phone_number_id"].to_s.presence
        end

        def valid?
          REQUIRED_KEYS.all? { |k| send(k).present? }
        end

        def to_json(*)
          { api_key: api_key, phone_number_id: phone_number_id }.to_json
        end

        def inspect
          "#<Messaging::Providers::ThreeSixtyDialog::Credentials phone_number_id=#{phone_number_id.inspect} [REDACTED]>"
        end
      end
    end
  end
end

module Messaging
  module Providers
    module MetaWhatsapp
      class Credentials
        REQUIRED_KEYS = %w[access_token phone_number_id business_account_id app_id].freeze

        attr_reader :access_token, :phone_number_id, :business_account_id, :app_id

        def self.from_json(json_string)
          data = JSON.parse(json_string.to_s)
          new(data)
        rescue JSON::ParserError
          new({})
        end

        def initialize(attrs = {})
          @access_token        = attrs["access_token"].to_s.presence
          @phone_number_id     = attrs["phone_number_id"].to_s.presence
          @business_account_id = attrs["business_account_id"].to_s.presence
          @app_id              = attrs["app_id"].to_s.presence
        end

        def valid?
          REQUIRED_KEYS.all? { |k| send(k).present? }
        end

        def to_json(*)
          { access_token: access_token, phone_number_id: phone_number_id,
            business_account_id: business_account_id, app_id: app_id }.to_json
        end

        def inspect
          "#<Messaging::Providers::MetaWhatsapp::Credentials phone_number_id=#{phone_number_id.inspect} [REDACTED]>"
        end
      end
    end
  end
end

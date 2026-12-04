module Messaging
  module Providers
    module MetaInstagram
      class Credentials
        REQUIRED_KEYS = %w[access_token page_id instagram_account_id].freeze

        attr_reader :access_token, :page_id, :instagram_account_id

        def self.from_json(json_string)
          data = JSON.parse(json_string.to_s)
          new(data)
        rescue JSON::ParserError
          new({})
        end

        def initialize(attrs = {})
          @access_token        = attrs["access_token"].to_s.presence
          @page_id             = attrs["page_id"].to_s.presence
          @instagram_account_id = attrs["instagram_account_id"].to_s.presence
        end

        def valid?
          REQUIRED_KEYS.all? { |k| send(k).present? }
        end

        def to_json(*)
          { access_token: access_token, page_id: page_id,
            instagram_account_id: instagram_account_id }.to_json
        end

        def inspect
          "#<Messaging::Providers::MetaInstagram::Credentials page_id=#{page_id.inspect} [REDACTED]>"
        end
      end
    end
  end
end

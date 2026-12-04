module OpenApi
  module V1
    module Serializers
      class WhatsappAccountSerializer
        def self.call(account)
          {
            id:               account.id,
            name:             account.name,
            phone_number:     account.phone_number,
            display_name:     account.display_name,
            channel:          account.channel,
            provider:         account.provider,
            status:           account.status,
            created_at:       account.created_at.iso8601,
            updated_at:       account.updated_at.iso8601
          }
        end
      end
    end
  end
end

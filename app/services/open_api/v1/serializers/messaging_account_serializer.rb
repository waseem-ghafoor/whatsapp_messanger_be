module OpenApi
  module V1
    module Serializers
      class MessagingAccountSerializer
        def self.call(account)
          {
            id:               account.id,
            name:             account.name,
            channel:          account.channel,
            provider:         account.provider,
            status:           account.status,
            webhook_status:   account.webhook_status,
            created_at:       account.created_at.iso8601,
            updated_at:       account.updated_at.iso8601
          }
        end

        def self.collection(accounts)
          accounts.map { |a| call(a) }
        end
      end
    end
  end
end

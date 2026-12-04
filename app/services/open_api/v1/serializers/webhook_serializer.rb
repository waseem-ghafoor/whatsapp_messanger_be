module OpenApi
  module V1
    module Serializers
      class WebhookSerializer
        def self.call(webhook, include_secret: false)
          result = {
            id:                   webhook.id,
            api_application_id:   webhook.api_application_id,
            url:                  webhook.url,
            events:               webhook.events,
            status:               webhook.status,
            description:          webhook.description,
            consecutive_failures: webhook.consecutive_failures,
            last_delivery_at:     webhook.last_delivery_at&.iso8601,
            last_success_at:      webhook.last_success_at&.iso8601,
            last_failure_at:      webhook.last_failure_at&.iso8601,
            created_at:           webhook.created_at.iso8601,
            updated_at:           webhook.updated_at.iso8601
          }
          result[:secret] = webhook.secret if include_secret
          result
        end
      end
    end
  end
end

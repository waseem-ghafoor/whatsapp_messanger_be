module Messaging
  module Providers
    module ThreeSixtyDialog
      class WebhookParser < Messaging::Providers::BaseWebhookParser
        STATUS_MAP = {
          "sent"      => "sent",
          "delivered" => "delivered",
          "read"      => "read",
          "failed"    => "failed"
        }.freeze

        private

        def normalize_status_string(raw_status)
          STATUS_MAP.fetch(raw_status, raw_status)
        end
      end
    end
  end
end

module Messaging
  module Providers
    module ThreeSixtyDialog
      class Adapter < Messaging::Providers::BaseAdapter
        def connection_check
          client = Client.new(credentials)

          account_data = client.phone_number

          account.update!(
            status:                :connected,
            connection_checked_at: Time.current,
            display_name:          account_data.dig("partner", "name") || account_data["name"],
            phone_number:          account_data.dig("waba_account", "phone_number") || account_data["phone_number"]
          )

          Messaging::Result.success(
            account: account_data
          )
        rescue Messaging::Error => e
          account.update!(status: :error, last_error: e.message.truncate(255))
          Messaging::Result.failure(code: "THREE_SIXTY_DIALOG_API_ERROR", message: e.message)
        end

        def send_message(message)
          client = Client.new(credentials)

          resp = client.send_text(
            to:   message.to_phone_number,
            body: message.body
          )

          wamid = resp.dig("messages", 0, "id")
          Messaging::Result.success(external_id: wamid)
        end

        def normalize_status(raw_status)
          WebhookParser::STATUS_MAP.fetch(raw_status.to_s, raw_status.to_s)
        end

        private

        def credentials_class
          Credentials
        end
      end
    end
  end
end

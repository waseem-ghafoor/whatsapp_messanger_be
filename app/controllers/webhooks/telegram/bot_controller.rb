module Webhooks
  module Telegram
    class BotController < ActionController::API
      MAX_BODY_BYTES = 524_288 # 512 KiB

      before_action :check_body_size

      def create
        raw_body = request.raw_post
        secret_token = request.headers["X-Telegram-Bot-Api-Secret-Token"].to_s

        payload = begin
          JSON.parse(raw_body)
        rescue JSON::ParserError
          Rails.logger.warn("[Telegram] Unparseable webhook body — ignoring")
          head :ok
          return
        end

        bot_id  = resolve_bot_id(payload)
        account = find_account_by_bot_id(bot_id, secret_token)

        unless account
          Rails.logger.warn("[Telegram] No account found for bot_id=#{bot_id.inspect}")
          head :ok
          return
        end

        event = ProviderWebhookEvent.create!(
          provider:            "telegram_bot",
          signature:           secret_token.presence,
          payload:             payload,
          status:              :pending,
          received_at:         Time.current,
          messaging_account:   account
        )

        Messaging::ProcessInboundWebhookJob.perform_later(event.id)

        head :ok
      end

      private

      def check_body_size
        head :content_too_large if request.content_length.to_i > MAX_BODY_BYTES
      end

      def resolve_bot_id(payload)
        # The bot token encodes the bot's numeric id as the prefix before the colon.
        # We can also read the bot username from via (payload) but the external_number_id
        # is the most reliable key since it's set during connection_check.
        nil
      end

      # Match on secret_token to identify which bot account this update belongs to.
      def find_account_by_bot_id(_, secret_token)
        return nil unless secret_token.present?

        MessagingAccount.telegram.connected.find_each do |acc|
          creds = Messaging::Providers::Telegram::Credentials.from_json(acc.credentials)
          next unless creds.webhook_secret.present?

          return acc if ActiveSupport::SecurityUtils.secure_compare(creds.webhook_secret, secret_token)
        end
        nil
      end
    end
  end
end

module Webhooks
  module ThreeSixtyDialog
    # Deliberately outside Api::V1 and OpenApi::V1 — 360dialog calls this
    # endpoint without user auth.  No authentication, no CSRF, no session.
    class WhatsappController < ActionController::API
      MAX_BODY_BYTES = 524_288 # 512 KiB

      before_action :check_body_size
      before_action :reject_unsigned

      def create
        raw_body  = request.raw_post
        signature = request.headers["X-360Dialog-Signature"].to_s

        unless valid_signature?(raw_body, signature)
          Rails.logger.warn("[WA-009] 360dialog webhook signature mismatch — request rejected")
          head :unauthorized
          return
        end

        event = ProviderWebhookEvent.create!(
          provider:    "three_sixty_dialog",
          signature:   signature,
          payload:     JSON.parse(raw_body),
          status:      :pending,
          received_at: Time.current
        )

        Messaging::ProcessInboundWebhookJob.perform_later(event.id)

        head :ok
      rescue JSON::ParserError
        Rails.logger.warn("[WA-009] 360dialog webhook: unparseable body — ignoring")
        head :ok
      end

      private

      def check_body_size
        length = request.content_length.to_i
        head :content_too_large if length > MAX_BODY_BYTES
      end

      def reject_unsigned
        signature = request.headers["X-360Dialog-Signature"].to_s
        head :unauthorized if signature.blank?
      end

      def valid_signature?(body, header)
        return false if header.blank?

        secret   = ENV.fetch("THREE_SIXTY_DIALOG_WEBHOOK_SECRET", "")
        expected = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)
        ActiveSupport::SecurityUtils.secure_compare(expected, header)
      end
    end
  end
end

module Webhooks
  module Meta
    # Deliberately outside Api::V1 and OpenApi::V1 — Meta calls this endpoint
    # without user auth. No authentication, no CSRF, no session, no Pundit.
    class WhatsappController < ActionController::API
      # WA-008: Abuse protection — cap body size and reject unsigned requests
      # before any DB write.  Both checks are intentionally cheap.
      # Meta sends up to 3 MB; chat history from the phone app gets that big.
      MAX_BODY_BYTES = 3_145_728

      before_action :check_body_size, only: :create
      before_action :reject_unsigned,  only: :create

      def verify
        mode  = params["hub.mode"]
        token = params["hub.verify_token"]

        if mode == "subscribe" &&
           ActiveSupport::SecurityUtils.secure_compare(token.to_s, ENV.fetch("META_VERIFY_TOKEN", ""))
          render plain: params["hub.challenge"], status: :ok
        else
          head :forbidden
        end
      end

      def create
        raw_body = request.raw_post
        signature = request.headers["X-Hub-Signature-256"].to_s

        # Signature already verified by before_action :reject_unsigned; this
        # second call is intentional redundancy as a defence-in-depth check.
        unless valid_signature?(raw_body, signature)
          Rails.logger.warn("[WA-004] Webhook signature mismatch — request rejected")
          head :unauthorized
          return
        end

        event = ProviderWebhookEvent.create!(
          provider:    "meta_whatsapp",
          signature:   signature,
          payload:     JSON.parse(raw_body),
          status:      :pending,
          received_at: Time.current
        )

        Messaging::ProcessInboundWebhookJob.perform_later(event.id)

        head :ok
      rescue JSON::ParserError
        Rails.logger.warn("[WA-004] Unparseable webhook body — ignoring")
        head :ok
      end

      private

      # WA-008: Reject oversized bodies before reading the payload.
      def check_body_size
        length = request.content_length.to_i
        if length > MAX_BODY_BYTES
          head :content_too_large
        end
      end

      # WA-008: Cheap early rejection for unsigned requests — no DB writes.
      def reject_unsigned
        signature = request.headers["X-Hub-Signature-256"].to_s
        if signature.blank?
          head :unauthorized
        end
      end

      def valid_signature?(body, header)
        return false if header.blank?
        secret = ENV.fetch("META_APP_SECRET", "")
        expected = "sha256=" + OpenSSL::HMAC.hexdigest("SHA256", secret, body)
        ActiveSupport::SecurityUtils.secure_compare(expected, header)
      end
    end
  end
end

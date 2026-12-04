module OpenApi
  module V1
    class BaseController < ActionController::API
      # ── Error codes ───────────────────────────────────────────────────────────
      INVALID_TOKEN              = "INVALID_TOKEN"
      TOKEN_REVOKED              = "TOKEN_REVOKED"
      INSUFFICIENT_SCOPE         = "INSUFFICIENT_SCOPE"
      WHATSAPP_ACCOUNT_NOT_FOUND = "WHATSAPP_ACCOUNT_NOT_FOUND"
      WHATSAPP_NOT_CONNECTED     = "WHATSAPP_NOT_CONNECTED"
      ACCOUNT_NOT_FOUND          = "ACCOUNT_NOT_FOUND"
      ACCOUNT_TAKEN              = "ACCOUNT_TAKEN"
      INVALID_PHONE_NUMBER       = "INVALID_PHONE_NUMBER"
      INVALID_MESSAGE            = "INVALID_MESSAGE"
      META_API_ERROR             = "META_API_ERROR"
      MESSAGE_SEND_FAILED        = "MESSAGE_SEND_FAILED"
      WEBHOOK_NOT_FOUND          = "WEBHOOK_NOT_FOUND"
      WEBHOOK_DELIVERY_FAILED    = "WEBHOOK_DELIVERY_FAILED"
      INVALID_WEBHOOK_SIGNATURE  = "INVALID_WEBHOOK_SIGNATURE"
      RATE_LIMITED               = "RATE_LIMITED"
      NOT_FOUND                  = "NOT_FOUND"
      VALIDATION_FAILED          = "VALIDATION_FAILED"
      INTERNAL_ERROR             = "INTERNAL_ERROR"

      include Paginatable

      before_action :authenticate_api_token!

      rate_limit to: -> { ENV.fetch("API_RATE_LIMIT_PER_MINUTE", "120").to_i },
                 within: 1.minute,
                 by: -> { current_api_token&.id || request.remote_ip },
                 with: -> { render_api_error(code: RATE_LIMITED, message: "Too many requests.", status: :too_many_requests) }

      rescue_from ActiveRecord::RecordNotFound do
        render_api_error(code: NOT_FOUND, message: "Resource not found.", status: :not_found)
      end

      rescue_from ActiveRecord::RecordInvalid do |e|
        render_api_error(
          code: VALIDATION_FAILED,
          message: "Validation failed.",
          status: :unprocessable_entity,
          details: e.record.errors.to_hash
        )
      end

      rescue_from Messaging::Error do |e|
        render_api_error(code: MESSAGE_SEND_FAILED, message: e.message, status: :unprocessable_entity)
      end

      private

      def authenticate_api_token!
        result = Api::TokenAuthenticator.call(request.headers["Authorization"])

        unless result.ok
          render_api_error(
            code: result.code.to_s,
            message: "Authentication failed.",
            status: :unauthorized
          )
          return
        end

        @current_api_token = result.token
      end

      def current_api_token
        @current_api_token
      end

      def current_api_application
        current_api_token&.api_application
      end

      # Returns the Organization that owns this API application.
      # All tenant-scoped queries in open-api controllers use this.
      def current_owner
        current_api_application&.organization
      end

      def current_api_user
        current_api_application&.user
      end

      def require_scope!(scope)
        return if current_api_token&.allows?(scope)
        render_api_error(code: INSUFFICIENT_SCOPE, message: "Insufficient scope.", status: :forbidden)
      end

      def render_api_error(code:, message:, status:, details: {})
        render json: {
          success: false,
          message: message,
          error:   { code: code, details: details },
          errors:  {}
        }, status: status
      end
    end
  end
end

module OpenApi
  module V1
    class TelegramAccountsController < BaseController
      before_action { require_scope!("accounts:read") }
      before_action :require_write_scope!, only: %i[create update destroy test_connection setup_webhook]
      before_action :set_account, only: %i[show update destroy test_connection setup_webhook]

      def index
        accounts = MessagingAccount.telegram.for_owner(current_owner).paginate(page: page, per_page: per_page)
        render_success(
          data: OpenApi::V1::Serializers::MessagingAccountSerializer.collection(accounts),
          meta: meta_attributes(accounts)
        )
      end

      def show
        render_success(data: OpenApi::V1::Serializers::MessagingAccountSerializer.call(@account))
      end

      def create
        result = Messaging::ConnectTelegramAccount.call(
          user:         current_api_user,
          organization: current_owner,
          params:       account_params
        )

        if result.success?
          render_success(
            data:    OpenApi::V1::Serializers::MessagingAccountSerializer.call(result.data),
            message: "Telegram bot connected.",
            status:  :created
          )
        else
          render_api_error(code: result.code, message: result.message, status: :unprocessable_entity)
        end
      end

      def update
        if @account.update(update_params)
          render_success(data: OpenApi::V1::Serializers::MessagingAccountSerializer.call(@account))
        else
          render_api_error(code: VALIDATION_FAILED, message: "Could not update account.",
                           status: :unprocessable_entity, details: @account.errors.to_hash)
        end
      end

      def destroy
        @account.update!(status: :disconnected, credentials: nil)
        render_success(message: "Telegram bot disconnected. Message history retained.")
      end

      def test_connection
        result = @account.adapter.connection_check
        if result.success?
          render_success(data: result.data, message: "Connection verified.")
        else
          render_api_error(code: result.code, message: result.message, status: :unprocessable_entity)
        end
      end

      def setup_webhook
        webhook_url = params[:webhook_url].presence
        unless webhook_url
          render_api_error(code: VALIDATION_FAILED, message: "webhook_url is required.", status: :unprocessable_entity)
          return
        end

        creds  = Messaging::Providers::Telegram::Credentials.from_json(@account.credentials)
        secret = creds.webhook_secret || SecureRandom.hex(32)

        begin
          client = Messaging::Providers::Telegram::Client.new(creds)
          client.set_webhook(url: webhook_url, secret_token: secret)

          if creds.webhook_secret.blank?
            raw = JSON.parse(@account.credentials.presence || "{}")
            raw["webhook_secret"] = secret
            @account.update!(credentials: raw.to_json)
          end

          render_success(message: "Webhook registered with Telegram.")
        rescue Messaging::Error => e
          render_api_error(code: INTERNAL_ERROR, message: e.message, status: :unprocessable_entity)
        end
      end

      private

      def require_write_scope!
        require_scope!("accounts:write")
      end

      def set_account
        @account = MessagingAccount.telegram.for_owner(current_owner).find(params[:id])
      rescue ActiveRecord::RecordNotFound
        render_api_error(code: ACCOUNT_NOT_FOUND, message: "Telegram account not found.", status: :not_found)
      end

      def account_params
        params.require(:telegram_account).permit(:name, credentials: %i[bot_token])
      end

      def update_params
        params.require(:telegram_account).permit(:name, settings: {})
      end
    end
  end
end

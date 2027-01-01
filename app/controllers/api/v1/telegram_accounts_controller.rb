module Api
  module V1
    class TelegramAccountsController < Api::V1::BaseController
      include RemovesMessagingAccount

      before_action :set_account, only: %i[show update destroy remove test_connection setup_webhook]

      def index
        accounts = policy_scope(MessagingAccount).telegram
        render_success(data: Messaging::Accounts::Serializer.collection(accounts))
      end

      def show
        render_success(data: Messaging::Accounts::Serializer.call(@account))
      end

      def create
        result = Messaging::ConnectTelegramAccount.call(
          user:         current_user,
          organization: current_organization,
          params:       account_params
        )

        if result.success?
          render_success(
            data:    Messaging::Accounts::Serializer.call(result.data),
            message: "Telegram bot connected.",
            status:  :created
          )
        else
          render_error(message: result.message, errors: { code: result.code })
        end
      end

      def update
        if @account.update(update_params)
          render_success(data: Messaging::Accounts::Serializer.call(@account))
        else
          render_error(message: "Could not update account.", errors: @account.errors.to_hash)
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
          render_error(message: result.message, errors: { code: result.code })
        end
      end

      def setup_webhook
        webhook_url = params[:webhook_url].presence
        unless webhook_url
          render_error(message: "webhook_url is required.")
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
          render_error(message: e.message)
        end
      end

      private

      def set_account
        @account = MessagingAccount.telegram.find(params[:id])
        authorize @account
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

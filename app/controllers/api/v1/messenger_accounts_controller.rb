module Api
  module V1
    class MessengerAccountsController < Api::V1::BaseController
      include RemovesMessagingAccount

      before_action :set_account, only: %i[show update destroy remove test_connection]

      def index
        accounts = policy_scope(MessagingAccount).facebook_messenger
        render_success(data: Messaging::Accounts::Serializer.collection(accounts))
      end

      def show
        render_success(data: Messaging::Accounts::Serializer.call(@account))
      end

      def create
        result = Messaging::ConnectAccount.call(
          user:         current_user,
          organization: current_organization,
          params:       account_params,
          provider:     "meta_messenger"
        )

        if result.success?
          render_success(
            data:    Messaging::Accounts::Serializer.call(result.data),
            message: "Messenger account connected.",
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
        render_success(message: "Account disconnected. Message history retained.")
      end

      def test_connection
        result = @account.adapter.connection_check
        if result.success?
          render_success(data: result.data, message: "Connection verified.")
        else
          render_error(message: result.message, errors: { code: result.code })
        end
      end

      private

      def set_account
        @account = MessagingAccount.facebook_messenger.find(params[:id])
        authorize @account
      end

      def account_params
        params.require(:messenger_account).permit(
          :name,
          credentials: %i[access_token page_id]
        )
      end

      def update_params
        params.require(:messenger_account).permit(:name, settings: {})
      end
    end
  end
end

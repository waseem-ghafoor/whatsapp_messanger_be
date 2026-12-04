module OpenApi
  module V1
    class InstagramAccountsController < BaseController
      before_action { require_scope!("accounts:read") }
      before_action :require_write_scope!, only: %i[create update destroy test_connection]
      before_action :set_account, only: %i[show update destroy test_connection]

      def index
        accounts = MessagingAccount.instagram.for_owner(current_owner).paginate(page: page, per_page: per_page)
        render_success(
          data: OpenApi::V1::Serializers::MessagingAccountSerializer.collection(accounts),
          meta: meta_attributes(accounts)
        )
      end

      def show
        render_success(data: OpenApi::V1::Serializers::MessagingAccountSerializer.call(@account))
      end

      def create
        result = Messaging::ConnectAccount.call(
          user:         current_api_user,
          organization: current_owner,
          params:       account_params,
          provider:     "meta_instagram"
        )

        if result.success?
          render_success(
            data:    OpenApi::V1::Serializers::MessagingAccountSerializer.call(result.data),
            message: "Instagram account connected.",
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
        render_success(message: "Account disconnected. Message history retained.")
      end

      def test_connection
        result = @account.adapter.connection_check
        if result.success?
          render_success(data: result.data, message: "Connection verified.")
        else
          render_api_error(code: result.code, message: result.message, status: :unprocessable_entity)
        end
      end

      private

      def require_write_scope!
        require_scope!("accounts:write")
      end

      def set_account
        @account = MessagingAccount.instagram.for_owner(current_owner).find(params[:id])
      rescue ActiveRecord::RecordNotFound
        render_api_error(code: ACCOUNT_NOT_FOUND, message: "Instagram account not found.", status: :not_found)
      end

      def account_params
        params.require(:instagram_account).permit(
          :name,
          credentials: %i[access_token page_id instagram_account_id]
        )
      end

      def update_params
        params.require(:instagram_account).permit(:name, settings: {})
      end
    end
  end
end

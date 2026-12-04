module Api
  module V1
    module WhatsappAccounts
      class MessagesController < Api::V1::BaseController
        before_action :set_account

        def create
          msg_params = message_params
          result = Messaging::SendMessage.call(
            account: @account,
            to:      msg_params[:to],
            type:    msg_params[:type] || "text",
            body:    msg_params.dig(:text, :body)
          )

          if result.success?
            render_success(
              data:    Messaging::Messages::Serializer.call(result.data),
              message: "Message queued.",
              status:  :created
            )
          else
            render_error(message: result.message, errors: { code: result.code })
          end
        end

        private

        def set_account
          @account = MessagingAccount.whatsapp.find(params[:whatsapp_account_id])
          authorize @account, :show?
        end

        def message_params
          params.require(:message).permit(:to, :type, text: [ :body ])
        end
      end
    end
  end
end

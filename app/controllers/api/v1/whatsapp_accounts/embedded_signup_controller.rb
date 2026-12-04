module Api
  module V1
    module WhatsappAccounts
      class EmbeddedSignupController < Api::V1::BaseController
        # GET /api/v1/whatsapp_accounts/embedded_signup/config
        # Returns only the public app_id and config_id — the app secret stays on the server.
        def config
          render_success(data: {
            app_id:    ENV.fetch("META_APP_ID", nil),
            config_id: ENV.fetch("META_EMBEDDED_SIGNUP_CONFIG_ID", nil)
          })
        end

        # POST /api/v1/whatsapp_accounts/embedded_signup
        # Body: { embedded_signup: { code:, waba_id:, phone_number_id:, name: } }
        def create
          result = Messaging::EmbeddedSignup.call(
            user:            current_user,
            organization:    current_organization,
            code:            signup_params[:code],
            waba_id:         signup_params[:waba_id],
            phone_number_id: signup_params[:phone_number_id],
            name:            signup_params[:name]
          )

          if result.success?
            render_success(
              data:    Messaging::Accounts::Serializer.call(result.data),
              message: "WhatsApp account connected via Meta.",
              status:  :created
            )
          else
            render_error(message: result.message, errors: { code: result.code })
          end
        end

        private

        def signup_params
          params.require(:embedded_signup).permit(:code, :waba_id, :phone_number_id, :name)
        end
      end
    end
  end
end

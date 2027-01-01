module Api
  module V1
    module WhatsappAccounts
      class EmbeddedSignupController < Api::V1::BaseController
        # GET /api/v1/whatsapp_accounts/embedded_signup/config
        # NOTE: must not be named `config` — that overrides ActionController#config
        # and makes every render recurse into this action (SystemStackError).
        # Returns only the public app_id and config_id — the app secret stays on the server.
        def signup_config
          render_success(data: {
            app_id:    ENV.fetch("META_APP_ID", nil),
            config_id: ENV.fetch("META_EMBEDDED_SIGNUP_CONFIG_ID", nil)
          })
        end

        # POST /api/v1/whatsapp_accounts/embedded_signup
        # Body: { embedded_signup: { access_token: (or legacy code:), waba_id:, phone_number_id:, name: } }
        def create
          connect_account(signup_params[:phone_number_id])
        end

        # POST /api/v1/whatsapp_accounts/embedded_signup/numbers
        # Body: { embedded_signup: { access_token: } }
        # Lists the WABAs and numbers the popup's token was granted, so the
        # customer can pick a number or add a new one to a WABA.
        def numbers
          return missing_token if signup_params[:access_token].blank?

          render_success(data: Messaging::EmbeddedSignup::Numbers.listing(access_token: signup_params[:access_token]))
        end

        # POST /api/v1/whatsapp_accounts/embedded_signup/phone_numbers
        # Body: { embedded_signup: { access_token:, waba_id:, cc:, phone_number:, verified_name:, code_method: } }
        # Adds a new number to the WABA and sends its verification code.
        def add_number
          return missing_token if signup_params[:access_token].blank?

          result = Messaging::EmbeddedSignup::AddNumber.create(
            access_token:  signup_params[:access_token],
            waba_id:       signup_params[:waba_id],
            cc:            signup_params[:cc],
            phone_number:  signup_params[:phone_number],
            verified_name: signup_params[:verified_name],
            code_method:   signup_params[:code_method]
          )
          render_add_number_result(result, message: "Verification code sent.")
        end

        # POST /api/v1/whatsapp_accounts/embedded_signup/phone_numbers/:phone_number_id/request_code
        # Body: { embedded_signup: { access_token:, code_method: } }
        def request_code
          return missing_token if signup_params[:access_token].blank?

          result = Messaging::EmbeddedSignup::AddNumber.request_code(
            access_token:    signup_params[:access_token],
            phone_number_id: params[:phone_number_id],
            code_method:     signup_params[:code_method]
          )
          render_add_number_result(result, message: "Verification code sent.")
        end

        # POST /api/v1/whatsapp_accounts/embedded_signup/phone_numbers/:phone_number_id/verify
        # Body: { embedded_signup: { access_token:, waba_id:, code:, name: } }
        # Verifies the code, then registers and connects the number.
        def verify_number
          return missing_token if signup_params[:access_token].blank?

          verified = Messaging::EmbeddedSignup::AddNumber.verify(
            access_token:    signup_params[:access_token],
            phone_number_id: params[:phone_number_id],
            code:            signup_params[:code]
          )
          return render_error(message: verified.message, errors: { code: verified.code }) if verified.failure?

          connect_account(params[:phone_number_id])
        end

        private

        def signup_params
          params.require(:embedded_signup).permit(
            :code, :access_token, :waba_id, :phone_number_id, :name,
            :cc, :phone_number, :verified_name, :code_method
          )
        end

        # Creates (or reconnects) the account for the chosen number.
        def connect_account(phone_number_id)
          result = Messaging::EmbeddedSignup.call(
            user:            current_user,
            organization:    current_organization,
            code:            signup_params[:code],
            access_token:    signup_params[:access_token],
            waba_id:         signup_params[:waba_id],
            phone_number_id: phone_number_id,
            name:            signup_params[:name]
          )

          if result.success?
            render_success(
              data:    Messaging::Accounts::Serializer.call(result.data),
              message: "WhatsApp account connected via Meta.",
              status:  :created
            )
          else
            Rails.logger.warn(
              "[EmbeddedSignup] failed code=#{result.code} message=#{result.message.inspect} " \
              "details=#{result.details.inspect} waba_id_from_popup=#{signup_params[:waba_id].present?} " \
              "phone_number_id_given=#{phone_number_id.present?}"
            )
            render_error(message: result.message, errors: { code: result.code, **result.details.slice(:candidates) })
          end
        end

        def missing_token
          render_error(message: "access_token is required.", errors: { code: "MISSING_TOKEN" })
        end

        def render_add_number_result(result, message:)
          if result.success?
            render_success(data: result.data, message: message)
          else
            render_error(message: result.message, errors: { code: result.code, **result.details.slice(:phone_number_id) })
          end
        end
      end
    end
  end
end

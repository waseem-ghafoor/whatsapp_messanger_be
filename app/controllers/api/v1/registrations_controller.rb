module Api
  module V1
    class RegistrationsController < DeviseTokenAuth::RegistrationsController
      include RecaptchaGuard

      def create
        return if recaptcha_failed?("signup")

        super
      end

      def sign_up_params
        params.permit(:first_name, :last_name, :email, :password, :password_confirmation)
      end

      # A manual sign-up must confirm its email before it can sign in —
      # devise_token_auth's #create then emails the confirmation link and
      # answers without auth headers (see User#email_confirmation_required).
      def build_resource
        super
        @resource.email_confirmation_required = true
        @resource.personal_organization_required = true
      end
    end
  end
end

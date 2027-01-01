module Api
  module V1
    module Auth
      # "Sign in with Google" / "Sign up with Google" — one endpoint for both.
      # The frontend's Google button returns an ID token (`credential`); we
      # verify it (Users::GoogleIdTokenVerifier), then sign in the user with
      # that email, creating the account when there isn't one yet. Responds
      # like devise_token_auth's own sign-in: the user JSON in `data`, plus
      # the auth token in the response headers.
      class GoogleController < BaseController
        skip_before_action :authenticate_user!

        # GET /api/v1/auth/google — the public OAuth client id the button needs.
        def show
          client_id = Users::GoogleIdTokenVerifier.client_id
          return render_error(message: "Google sign-in isn't configured.", status: :not_found) unless client_id

          render json: { data: { client_id: client_id } }, status: :ok
        end

        # POST /api/v1/auth/google { credential }
        def create
          claims = Users::GoogleIdTokenVerifier.call(params[:credential])
          user = find_or_create_user(claims)

          token = user.create_token
          user.save!
          response.headers.merge!(user.build_auth_headers(token.token, token.client))

          render json: { data: user.token_validation_response }, status: :ok
        rescue Users::GoogleIdTokenVerifier::InvalidToken => e
          render_error(message: e.message, status: :unauthorized)
        end

        private

        def find_or_create_user(claims)
          email = claims["email"].downcase
          user = User.find_by(email: email)
          if user
            # Google has verified this address, so it also confirms an
            # account that signed up manually but never clicked its link.
            user.confirm unless user.confirmed?
            return user
          end

          User.create!(
            email: email,
            uid: email,
            provider: "email",
            first_name: claims["given_name"].presence || email.split("@").first,
            last_name: claims["family_name"],
            # Random and never shown — Google is how this account signs in
            # (devise requires some password to be set).
            password: SecureRandom.base58(32),
            personal_organization_required: true
          )
        end
      end
    end
  end
end

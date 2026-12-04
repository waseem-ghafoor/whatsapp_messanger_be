module Api
  module V1
    module ApiApplications
      class TokensController < BaseController
        before_action :set_application

        def create
          token, raw = ApiToken.generate
          token.api_application = @application
          token.name = params[:name]
          token.scopes = params.fetch(:scopes, ApiToken::DEFAULT_SCOPES)
          token.expires_at = params[:expires_at].present? ? Time.parse(params[:expires_at]) : nil
          token.save!

          render_success(
            data: serialize(token, raw_token: raw),
            message: "Token created. The raw token will not be shown again.",
            status: :created
          )
        end

        def destroy
          token = @application.api_tokens.find(params[:id])
          token.revoke!
          render_success(message: "Token revoked.")
        end

        private

        def set_application
          @application = ApiApplication.for_owner(current_user).find(params[:api_application_id])
        end

        def serialize(token, raw_token: nil)
          result = {
            id:          token.id,
            name:        token.name,
            token_prefix: token.token_prefix,
            scopes:      token.scopes,
            expires_at:  token.expires_at&.iso8601,
            revoked_at:  token.revoked_at&.iso8601,
            last_used_at: token.last_used_at&.iso8601,
            created_at:  token.created_at.iso8601
          }
          result[:token] = raw_token if raw_token
          result
        end
      end
    end
  end
end

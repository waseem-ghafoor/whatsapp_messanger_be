module Api
  module V1
    class CableTokensController < Api::V1::BaseController
      def create
        render_success(data: { token: ApplicationCable::Connection.token_for(current_user) })
      end
    end
  end
end

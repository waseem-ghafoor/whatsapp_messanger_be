module OpenApi
  module V1
    class PingsController < BaseController
      # Liveness probe: deliberately unauthenticated (WA-001 scoped open-api auth
      # out). An integrator must be able to verify base URL and reachability
      # BEFORE they hold a token, and monitoring must reach it without one —
      # a probe you cannot call without a token cannot diagnose a token problem.
      # Rate limiting still applies (by remote IP, per the base controller).
      skip_before_action :authenticate_api_token!, only: :show

      def show
        render_success(data: { pong: true }, message: "pong")
      end
    end
  end
end

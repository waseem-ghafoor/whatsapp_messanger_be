module Api
  module V1
    # One-click Facebook Login connect for Messenger and Instagram.
    # The manual (paste-your-token) endpoints on messenger_accounts and
    # instagram_accounts are unchanged; this is an alternative way in.
    class MetaConnectController < Api::V1::BaseController
      SCOPES = {
        "facebook_messenger" => %w[pages_show_list pages_messaging pages_manage_metadata
                                   pages_read_engagement business_management],
        "instagram"          => %w[pages_show_list pages_messaging pages_manage_metadata
                                   pages_read_engagement business_management
                                   instagram_basic instagram_manage_messages]
      }.freeze

      # GET /api/v1/meta_connect/settings?channel=facebook_messenger
      # Public values only — the app secret never leaves the server.
      def settings
        channel = params[:channel].to_s
        render_success(data: {
          app_id:          ENV.fetch("META_APP_ID", nil),
          graph_version:   ENV.fetch("META_GRAPH_API_VERSION", "v19.0"),
          login_config_id: ENV.fetch("META_LOGIN_CONFIG_ID", nil).presence,
          scopes:          SCOPES.fetch(channel, SCOPES["facebook_messenger"])
        })
      end

      # POST /api/v1/meta_connect/sessions  { access_token: "<from FB.login>" } (or legacy { code: })
      # => { session: "<opaque>", pages: [{ id, name, instagram, connected }] }
      def create_session
        result = Messaging::MetaConnect::StartSession.call(
          user: current_user, organization: current_organization,
          code: params[:code], access_token: params[:access_token]
        )
        respond(result)
      end

      # POST /api/v1/meta_connect/pages
      #   { session:, channel: "facebook_messenger"|"instagram", page_ids: [] }
      # => [{ page_id, name, ok, account?, error? }]
      def connect_pages
        result = Messaging::MetaConnect::ConnectPages.call(
          user: current_user, organization: current_organization,
          session: params[:session], channel: params[:channel],
          page_ids: params[:page_ids]
        )
        respond(result)
      end

      private

      def respond(result)
        if result.success?
          render_success(data: result.data)
        else
          render_error(message: result.message, errors: { code: result.code })
        end
      end
    end
  end
end

module Messaging
  module MetaConnect
    # Step 1 of one-click connect: turn the code from the Facebook Login popup
    # into a long-lived user token, then list the Pages (and any linked
    # Instagram professional accounts) the customer manages.
    #
    # Returns Result.success(session: <encrypted blob>, pages: [...]) where each
    # page has only display data — no tokens leave the server.
    class StartSession
      PAGE_FIELDS = "id,name,access_token,instagram_business_account{id,username,name}".freeze

      # Accepts either the user access token FB.login returns (preferred: no
      # redirect_uri to match) or an authorization code (legacy code flow).
      def self.call(user:, organization:, code: nil, access_token: nil, graph: Graph.new)
        new(user: user, organization: organization, code: code, access_token: access_token, graph: graph).call
      end

      def initialize(user:, organization:, code:, access_token:, graph:)
        @user         = user
        @organization = organization
        @code         = code.to_s
        @access_token = access_token.to_s
        @graph        = graph
      end

      def call
        if @code.blank? && @access_token.blank?
          return Result.failure(code: "MISSING_CODE", message: "Facebook did not return an authorization code.")
        end

        # fb_exchange_token only succeeds for tokens issued to our own app, so a
        # token minted for another app is rejected here by Meta.
        short = @access_token.presence || @graph.exchange_code(@code)["access_token"]
        long  = @graph.exchange_for_long_lived(short)["access_token"].presence || short
        pages = self.class.fetch_pages(@graph, long)

        Result.success(
          session: SessionToken.encode(user: @user, organization: @organization, user_token: long),
          pages:   pages.map { |p| present(p) }
        )
      rescue KeyError => e
        Rails.logger.error("[MetaConnect::StartSession] missing ENV #{e.key}")
        Result.failure(code: "META_NOT_CONFIGURED", message: "Meta app is not configured on the server (#{e.key}).")
      rescue Messaging::Error => e
        Rails.logger.error("[MetaConnect::StartSession] #{e.class}: #{e.message}")
        Result.failure(code: "META_API_ERROR", message: e.message)
      end

      # Every Page the user token can manage, following Graph pagination.
      def self.fetch_pages(graph, user_token)
        pages = []
        after = nil
        10.times do
          params = { fields: PAGE_FIELDS, limit: 100 }
          params[:after] = after if after
          resp = graph.get("/me/accounts", params, token: user_token)
          pages.concat(Array(resp["data"]))
          after = resp.dig("paging", "cursors", "after")
          break if after.blank? || resp.dig("paging", "next").blank?
        end
        pages
      end

      private

      def present(page)
        ig = page["instagram_business_account"]
        {
          id:        page["id"],
          name:      page["name"],
          instagram: ig && { id: ig["id"], username: ig["username"], name: ig["name"] },
          connected: connected_channels(page["id"], ig&.dig("id"))
        }
      end

      # Channels this Page is already live on in the current organization, so
      # the picker can label them "Connected" instead of offering them again.
      def connected_channels(page_id, ig_id)
        scope = MessagingAccount.where(organization: @organization).where.not(status: :disconnected)
        channels = []
        channels << "facebook_messenger" if scope.exists?(provider: "meta_messenger", external_number_id: page_id)
        channels << "instagram" if ig_id && scope.exists?(provider: "meta_instagram", external_number_id: ig_id)
        channels
      end
    end
  end
end

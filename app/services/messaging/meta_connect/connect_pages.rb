module Messaging
  module MetaConnect
    # Step 2 of one-click connect: for each Page the customer picked, build the
    # same credentials the manual form collects, then create the account via
    # Messaging::ConnectAccount (or refresh the token of an account this
    # organization already has), and subscribe the Page to our webhooks so
    # inbound messages arrive.
    #
    # Page tokens are re-fetched from Meta here; ids sent by the browser are
    # only used to pick from the Pages the customer actually manages.
    class ConnectPages
      CHANNELS = {
        "facebook_messenger" => {
          provider: "meta_messenger",
          fields:   "messages,messaging_postbacks,message_deliveries,message_reads"
        },
        "instagram" => {
          provider: "meta_instagram",
          fields:   "messages"
        }
      }.freeze

      def self.call(user:, organization:, session:, channel:, page_ids:, graph: Graph.new)
        new(user: user, organization: organization, session: session,
            channel: channel, page_ids: page_ids, graph: graph).call
      end

      def initialize(user:, organization:, session:, channel:, page_ids:, graph:)
        @user         = user
        @organization = organization
        @session      = session
        @channel      = channel.to_s
        @page_ids     = Array(page_ids).map(&:to_s).uniq
        @graph        = graph
      end

      def call
        config = CHANNELS[@channel]
        return Result.failure(code: "UNKNOWN_CHANNEL", message: "Unsupported channel.") unless config
        return Result.failure(code: "NO_PAGES_SELECTED", message: "Select at least one Page.") if @page_ids.empty?

        user_token = SessionToken.decode(@session, user: @user, organization: @organization)
        unless user_token
          return Result.failure(code: "SESSION_EXPIRED",
                                message: "Your Facebook session expired. Please click Connect with Facebook again.")
        end

        pages = StartSession.fetch_pages(@graph, user_token).index_by { |p| p["id"].to_s }
        results = @page_ids.map { |id| connect_one(pages[id], id, config) }
        Result.success(results)
      rescue Messaging::Error => e
        Result.failure(code: "META_API_ERROR", message: e.message)
      end

      private

      def connect_one(page, page_id, config)
        return failed(page_id, "You don't manage this Page, or permission was not granted.") unless page

        creds = credentials_for(page)
        return failed(page_id, "This Page has no linked Instagram professional account.", page) unless creds

        result = existing_account(config[:provider], page) ? reconnect(page, creds) : create(page, creds, config)
        return failed(page_id, result.message, page) if result.failure?

        account = result.data
        subscribe(page, config[:fields], account)
        { page_id: page_id, name: page["name"], ok: true, account: Messaging::Accounts::Serializer.call(account.reload) }
      end

      def credentials_for(page)
        base = { "access_token" => page["access_token"], "page_id" => page["id"].to_s }
        return base if @channel == "facebook_messenger"

        ig_id = page.dig("instagram_business_account", "id")
        ig_id.present? ? base.merge("instagram_account_id" => ig_id.to_s) : nil
      end

      # Messenger accounts are keyed by Page id; Instagram accounts by the IG
      # account id (set by the Instagram adapter's connection check).
      def external_id(page)
        @channel == "instagram" ? page.dig("instagram_business_account", "id").to_s : page["id"].to_s
      end

      def existing_account(provider, page)
        @existing ||= {}
        @existing[page["id"]] ||= MessagingAccount.find_by(provider: provider, external_number_id: external_id(page))
      end

      def create(page, creds, _config)
        name = @channel == "instagram" ? (page.dig("instagram_business_account", "username").presence || page["name"]) : page["name"]
        Messaging::ConnectAccount.call(
          user: @user, organization: @organization,
          params: { "name" => name, "credentials" => creds },
          provider: CHANNELS[@channel][:provider]
        )
      end

      # Same Page connected before in this organization (possibly disconnected
      # or with a dead token): refresh credentials instead of failing on the
      # unique index.
      def reconnect(page, creds)
        account = existing_account(CHANNELS[@channel][:provider], page)
        if account.organization_id != @organization.id
          return Result.failure(code: "ACCOUNT_TAKEN", message: "This account is already connected to another workspace.")
        end

        account.update!(credentials: creds.to_json, status: :pending, last_error: nil)
        account.adapter.connection_check.then { |check| check.failure? ? check : Result.success(account) }
      end

      # Best-effort: a failed subscription doesn't undo the connection (sending
      # still works), but it is surfaced so the customer/ops can retry.
      def subscribe(page, fields, account)
        @graph.post("/#{page['id']}/subscribed_apps", { subscribed_fields: fields }, token: page["access_token"])
      rescue Messaging::Error => e
        account.update!(webhook_status: :failing, last_error: "Webhook subscription failed: #{e.message}".truncate(255))
      end

      def failed(page_id, message, page = nil)
        { page_id: page_id, name: page&.dig("name"), ok: false, error: message }
      end
    end
  end
end

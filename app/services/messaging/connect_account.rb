module Messaging
  class ConnectAccount
    # Maps each provider to the channel it serves.
    PROVIDER_CHANNEL = {
      "meta_whatsapp"    => "whatsapp",
      "three_sixty_dialog" => "whatsapp",
      "meta_messenger"   => "facebook_messenger",
      "meta_instagram"   => "instagram"
    }.freeze

    def self.call(user:, organization:, params:, provider: "meta_whatsapp")
      new(user: user, organization: organization, params: params, provider: provider).call
    end

    def initialize(user:, organization:, params:, provider:)
      @user         = user
      @organization = organization
      @params       = params.to_h.stringify_keys
      @provider     = provider.to_s
    end

    def call
      channel = PROVIDER_CHANNEL[@provider]
      return Messaging::Result.failure(code: "UNKNOWN_PROVIDER", message: "Provider not supported") unless channel

      adapter_class = Messaging::Registry.providers[@provider]
      return Messaging::Result.failure(code: "UNKNOWN_PROVIDER", message: "Provider not supported") unless adapter_class

      creds_attrs = extract_credentials

      adapter_instance = adapter_class.new
      begin
        adapter_instance.validate_credentials(creds_attrs)
      rescue Messaging::PermanentError => e
        return Messaging::Result.failure(code: "VALIDATION_FAILED", message: e.message)
      end

      account = MessagingAccount.new(
        user:               @user,
        organization:       @organization,
        channel:            channel,
        provider:           @provider,
        name:               @params["name"].presence || default_name(channel),
        credentials:        creds_attrs.to_json,
        external_number_id: creds_attrs["phone_number_id"] || creds_attrs["page_id"],
        external_account_id: creds_attrs["business_account_id"] || creds_attrs["instagram_account_id"],
        external_app_id:    creds_attrs["app_id"],
        status:             "pending",
        webhook_status:     "unverified"
      )

      unless account.save
        return Messaging::Result.failure(
          code: "VALIDATION_FAILED",
          message: "Account could not be saved",
          details: account.errors.to_hash
        )
      end

      adapter_instance.account = account
      check = adapter_instance.connection_check
      return check if check.failure?

      Messaging::Result.success(account.reload)
    rescue ActiveRecord::RecordNotUnique
      Messaging::Result.failure(
        code: "ACCOUNT_TAKEN",
        message: "This account is already connected"
      )
    end

    private

    def extract_credentials
      @params.fetch("credentials", {}).stringify_keys
    end

    def default_name(channel)
      case channel
      when "whatsapp"           then "WhatsApp Account"
      when "facebook_messenger" then "Messenger Account"
      when "instagram"          then "Instagram Account"
      else "Account"
      end
    end
  end
end

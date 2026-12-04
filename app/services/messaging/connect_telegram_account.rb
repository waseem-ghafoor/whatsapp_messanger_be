module Messaging
  class ConnectTelegramAccount
    def self.call(user:, organization:, params:)
      new(user: user, organization: organization, params: params).call
    end

    def initialize(user:, organization:, params:)
      @user         = user
      @organization = organization
      @params       = params.to_h.stringify_keys
    end

    def call
      creds_attrs = extract_credentials

      adapter = Messaging::Providers::Telegram::Adapter.new
      begin
        adapter.validate_credentials(creds_attrs)
      rescue Messaging::PermanentError => e
        return Messaging::Result.failure(code: "VALIDATION_FAILED", message: e.message)
      end

      creds_json = { bot_token: creds_attrs["bot_token"] }.to_json

      account = MessagingAccount.new(
        user:           @user,
        organization:   @organization,
        channel:        "telegram",
        provider:       "telegram_bot",
        name:           @params["name"].presence || "Telegram Bot",
        credentials:    creds_json,
        status:         "pending",
        webhook_status: "unverified"
      )

      unless account.save
        return Messaging::Result.failure(
          code:    "VALIDATION_FAILED",
          message: "Account could not be saved",
          details: account.errors.to_hash
        )
      end

      adapter.account = account
      check = adapter.connection_check
      return check if check.failure?

      Messaging::Result.success(account.reload)
    rescue ActiveRecord::RecordNotUnique
      Messaging::Result.failure(
        code:    "BOT_ALREADY_CONNECTED",
        message: "This Telegram bot is already connected to another account"
      )
    end

    private

    def extract_credentials
      @params.fetch("credentials", {}).stringify_keys
    end
  end
end

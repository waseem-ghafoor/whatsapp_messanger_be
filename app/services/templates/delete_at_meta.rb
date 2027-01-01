module Templates
  # Delete a template at Meta (all languages), then soft-mark it locally.
  # Note: Meta blocks the template name for 30 days after deletion.
  #
  # Usage:
  #   result = Templates::DeleteAtMeta.call(template)
  class DeleteAtMeta
    Result = Struct.new(:success?, :error, keyword_init: true)

    def self.call(template)
      new(template).call
    end

    def initialize(template)
      @template = template
    end

    def call
      account = @template.messaging_account
      client  = Messaging::Providers::MetaWhatsapp::Client.new(account.credentials_object)
      waba_id = account.external_account_id

      client.delete_template(waba_id, name: @template.name, hsm_id: @template.provider_id)

      @template.update!(status: "deleted")
      Result.new(success?: true)
    rescue Messaging::PermanentError => e
      # Template may already be deleted at Meta — still mark locally
      @template.update!(status: "deleted")
      Rails.logger.warn("[Templates::DeleteAtMeta] Meta returned permanent error (marking deleted locally): #{e.message}")
      Result.new(success?: true)
    rescue Messaging::Error => e
      Result.new(success?: false, error: "Meta API error: #{e.message}")
    end
  end
end

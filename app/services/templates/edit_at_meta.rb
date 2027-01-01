module Templates
  # Push an edit to an already-approved or rejected template at Meta.
  # Meta allows 1 edit per 24 h and 10 edits per 30 days on approved templates.
  #
  # Usage:
  #   result = Templates::EditAtMeta.call(template)
  class EditAtMeta
    Result = Struct.new(:success?, :error, :template, keyword_init: true)

    def self.call(template)
      new(template).call
    end

    def initialize(template)
      @template = template
    end

    def call
      return Result.new(success?: false, error: "Template has no Meta provider_id") if @template.provider_id.blank?

      unless @template.editable_at_meta?
        return Result.new(success?: false, error: "Meta allows at most 1 edit per 24 hours for approved templates")
      end

      if @template.edit_limit_reached?
        return Result.new(success?: false, error: "Meta allows at most 10 edits per 30 days for approved templates")
      end

      errors = Templates::Validate.call(
        @template.components,
        category:         @template.category,
        parameter_format: @template.parameter_format
      )
      return Result.new(success?: false, error: errors.first, template: @template) if errors.any?

      client  = client_for_template
      payload = Templates::PayloadBuilder.edit_payload(@template)

      client.edit_template(@template.provider_id, payload)

      @template.update!(
        last_edited_at: Time.current,
        edit_count_30d: @template.edit_count_30d.to_i + 1,
        status:         "pending"   # Meta re-reviews after edit
      )

      Result.new(success?: true, template: @template)
    rescue Messaging::Error => e
      Result.new(success?: false, error: "Meta API error: #{e.message}", template: @template)
    end

    private

    def client_for_template
      account = @template.messaging_account
      Messaging::Providers::MetaWhatsapp::Client.new(account.credentials_object)
    end
  end
end

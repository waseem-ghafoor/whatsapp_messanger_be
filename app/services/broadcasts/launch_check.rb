module Broadcasts
  # Everything that must hold before a broadcast may send. Returns a list of
  # human-readable problems; empty means it can launch (or resume).
  class LaunchCheck
    SENDABLE_CATEGORIES = %w[marketing].freeze

    def self.call(broadcast)
      new(broadcast).call
    end

    def initialize(broadcast)
      @broadcast = broadcast
      @template  = broadcast.message_template
      @account   = broadcast.messaging_account
    end

    def call
      errors = []
      errors << "WhatsApp account is not connected" unless @account&.whatsapp? && @account.sendable?

      if @template.nil?
        errors << "Choose a message template"
      else
        errors.concat(template_errors)
      end

      if @broadcast.broadcast_recipients.where(status: "pending").none?
        errors << "Add at least one opted-in contact"
      end
      errors
    end

    private

    def template_errors
      errors = []
      unless @template.approved?
        errors << "Template \"#{@template.name}\" is #{@template.status || 'not submitted'}; Meta must approve it first"
      end
      unless SENDABLE_CATEGORIES.include?(@template.category)
        errors << "Broadcasts need a MARKETING template (this one is #{@template.category || 'uncategorised'})"
      end
      if @template.messaging_account_id != @account&.id
        errors << "Template belongs to a different WhatsApp account"
      end

      unsupported = TemplateVariables.call(@template).unsupported
      errors << "Templates with #{unsupported.join(', ')} components cannot be broadcast yet" if unsupported.any?

      errors.concat(VariableResolver.new(@template, @broadcast.template_params).mapping_errors)
      errors
    end
  end
end

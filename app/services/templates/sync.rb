module Templates
  # Pull all templates from Meta for one MessagingAccount and upsert locally.
  # Creates missing, updates changed, marks locally-present-but-Meta-absent as deleted.
  #
  # Usage:
  #   Templates::Sync.call(messaging_account)
  class Sync
    STATUS_MAP = {
      "APPROVED"         => "approved",
      "PENDING"          => "pending",
      "REJECTED"         => "rejected",
      "PAUSED"           => "paused",
      "DISABLED"         => "disabled",
      "IN_APPEAL"        => "in_appeal",
      "LIMIT_EXCEEDED"   => "limit_exceeded",
      "PENDING_DELETION" => "pending_deletion",
      "DELETED"          => "deleted"
    }.freeze

    def self.call(account)
      new(account).call
    end

    def initialize(account)
      @account = account
    end

    def call
      return unless @account.provider == "meta_whatsapp"

      client  = Messaging::Providers::MetaWhatsapp::Client.new(@account.credentials_object)
      waba_id = @account.external_account_id

      remote_templates = fetch_all(client, waba_id)
      return if remote_templates.nil?

      seen_provider_ids = []

      remote_templates.each do |remote|
        provider_id = remote["id"]
        seen_provider_ids << provider_id

        tmpl = @account.message_templates.find_or_initialize_by(provider_id: provider_id)

        tmpl.assign_attributes(
          name:             remote["name"],
          language:         remote["language"],
          category:         remote["category"]&.downcase,
          status:           STATUS_MAP[remote["status"]] || remote["status"]&.downcase || "pending",
          waba_status:      remote["status"],
          components:       remote["components"] || [],
          quality_score:    remote.dig("quality_score", "score"),
          rejection_reason: remote["rejection_reason"],
          previous_category: remote["previous_category"]&.downcase,
          parameter_format: remote["parameter_format"]&.downcase || "positional",
          organization:     @account.organization
        )

        tmpl.save! if tmpl.changed?
      end

      # Mark templates no longer at Meta as deleted
      @account.message_templates
              .where.not(provider_id: [ nil ] + seen_provider_ids)
              .where.not(status: "deleted")
              .update_all(status: "deleted")

      Rails.logger.info("[Templates::Sync] Synced #{remote_templates.size} templates for account #{@account.id}")
    rescue Messaging::Error => e
      Rails.logger.error("[Templates::Sync] Failed for account #{@account.id}: #{e.message}")
    end

    private

    def fetch_all(client, waba_id)
      all    = []
      cursor = nil

      loop do
        resp   = client.list_templates(waba_id, after: cursor)
        data   = resp["data"]
        break unless data.is_a?(Array)
        all.concat(data)

        cursor = resp.dig("paging", "cursors", "after")
        break if cursor.blank? || resp.dig("paging", "next").blank?
      end

      all
    end
  end
end

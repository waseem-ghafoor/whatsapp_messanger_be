module Messaging
  module Providers
    module MetaWhatsapp
      class WebhookParser < Messaging::Providers::BaseWebhookParser
        # Meta sends template lifecycle changes as separate "changes" entries
        # with field names like "message_template_status_update".
        TEMPLATE_FIELDS = %w[
          message_template_status_update
          message_template_quality_update
          template_category_update
          message_template_components_update
        ].freeze

        # ParsedTemplateUpdate carries a template event from Meta.
        ParsedTemplateUpdate = Data.define(
          :waba_id,
          :template_id,
          :template_name,
          :event,          # :status | :quality | :category | :components
          :status,         # new WABA status string, e.g. "APPROVED"
          :quality_score,  # "GREEN" / "YELLOW" / "RED"
          :rejection_reason,
          :new_category,
          :previous_category,
          :components      # updated components array for components_update
        )

        def call
          results = super   # handles messages + statuses from "messages" field

          Array(@payload["entry"]).each do |entry|
            Array(entry["changes"]).each do |change|
              field = change["field"].to_s
              next unless TEMPLATE_FIELDS.include?(field)

              value = change["value"]
              next unless value.is_a?(Hash)

              results << parse_template_update(field, value)
            end
          end

          results
        end

        private

        def parse_template_update(field, value)
          event = field_to_event(field)

          ParsedTemplateUpdate.new(
            waba_id:          value["message_template_id"]&.then { value["business_id"] } || value["waba_id"] || value["id"],
            template_id:      value["message_template_id"]&.to_s || value["id"]&.to_s,
            template_name:    value["message_template_name"] || value["name"],
            event:            event,
            status:           value["event"]&.upcase || value["new_status"]&.upcase,
            quality_score:    value.dig("message_template_quality", "score") || value["quality_score"],
            rejection_reason: value["rejection_reason"] || value["reason"],
            new_category:     value["new_category"]&.downcase,
            previous_category: value["previous_category"]&.downcase,
            components:       value["components"]
          )
        end

        def field_to_event(field)
          case field
          when "message_template_status_update"   then :status
          when "message_template_quality_update"  then :quality
          when "template_category_update"         then :category
          when "message_template_components_update" then :components
          else :unknown
          end
        end
      end
    end
  end
end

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

        # Sent for numbers that are also in use in the WhatsApp Business app.
        APP_FIELDS = %w[smb_message_echoes history smb_app_state_sync account_update].freeze
        MEDIA_PLACEHOLDER = "media_placeholder".freeze

        # Messages exchanged with one contact outside our inbox: sent from the
        # phone app just now, or (historical) part of its older chats.
        ParsedThread        = Data.define(:account_phone_number_id, :contact_phone, :messages, :historical)
        ParsedThreadMessage = Data.define(:direction, :status, :parsed)
        ParsedAppContacts   = Data.define(:account_phone_number_id, :contacts) # [{ phone:, name: }], name nil = removed
        ParsedAppDisconnect = Data.define(:waba_id, :reason)

        def call
          app_changes = take_app_changes
          results = super   # handles messages + statuses from "messages" field
          app_changes.each { |entry_id, change| results.concat(parse_app_change(entry_id, change)) }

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

        # Splits the phone-app changes off, so that old messages in them are
        # never mistaken for new ones by the base parser.
        def take_app_changes
          taken   = []
          entries = Array(@payload["entry"]).map do |entry|
            app, rest = Array(entry["changes"]).partition { |c| APP_FIELDS.include?(c["field"]) && c["value"].is_a?(Hash) }
            app.each { |change| taken << [ entry["id"], change ] }
            entry.merge("changes" => rest)
          end
          @payload = @payload.merge("entry" => entries)
          taken
        end

        def parse_app_change(entry_id, change)
          value = change["value"]
          case change["field"]
          when "smb_message_echoes" then loose_threads(value, historical: false)
          when "history"            then history_threads(value) + loose_threads(value, historical: true)
          when "smb_app_state_sync" then app_contacts(value)
          when "account_update"     then app_disconnect(entry_id, value)
          end
        end

        def history_threads(value)
          Array(value["history"]).flat_map { |chunk| Array(chunk["threads"]) }.filter_map do |thread|
            build_thread(value, thread["id"], Array(thread["messages"]), historical: true)
          end
        end

        # Messages that aren't grouped by contact: echoes, and history media.
        def loose_threads(value, historical:)
          messages = Array(value["message_echoes"]) + Array(value["messages"])
          messages.group_by { |m| sent_by_business?(value, m) ? m["to"] : m["from"] }.filter_map do |contact, msgs|
            build_thread(value, contact, msgs, historical: historical)
          end
        end

        def build_thread(value, contact, messages, historical:)
          phone_number_id = value.dig("metadata", "phone_number_id")
          contact         = digits(contact)
          return if phone_number_id.blank? || contact.blank? || messages.empty?

          items = messages.map do |m|
            ParsedThreadMessage.new(
              direction: sent_by_business?(value, m) ? :outbound : :inbound,
              status:    m.dig("history_context", "status"),
              parsed:    parse_message(phone_number_id, m, {})
            )
          end
          ParsedThread.new(account_phone_number_id: phone_number_id, contact_phone: contact, messages: items, historical: historical)
        end

        def sent_by_business?(value, message)
          digits(message["from"]) == digits(value.dig("metadata", "display_phone_number"))
        end

        def app_contacts(value)
          contacts = Array(value["state_sync"]).filter_map do |item|
            phone = digits(item.dig("contact", "phone_number"))
            next if item["type"] != "contact" || phone.blank?

            name = item.dig("contact", "full_name").presence || item.dig("contact", "first_name").presence
            { phone: phone, name: item["action"] == "remove" ? nil : name }
          end
          return [] if contacts.empty?

          [ ParsedAppContacts.new(account_phone_number_id: value.dig("metadata", "phone_number_id"), contacts: contacts) ]
        end

        def app_disconnect(entry_id, value)
          return [] unless value["event"] == "PARTNER_REMOVED"

          [ ParsedAppDisconnect.new(waba_id: value.dig("waba_info", "waba_id") || entry_id,
                                    reason:  value.dig("disconnection_info", "reason") || "PARTNER_REMOVED") ]
        end

        def digits(phone)
          phone.to_s.gsub(/\D/, "")
        end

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

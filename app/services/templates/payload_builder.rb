module Templates
  # Builds the JSON payload Meta expects for template create/edit.
  # Also builds the per-send component array from a template + variable values.
  class PayloadBuilder
    # ── Template creation / edit payload ──────────────────────────────────────

    # Converts a stored MessageTemplate into the body for POST /{waba_id}/message_templates
    def self.create_payload(template)
      {
        name:             template.name,
        language:         template.language,
        category:         template.category&.upcase,
        components:       template.components,
        parameter_format: template.parameter_format&.upcase || "POSITIONAL"
      }.tap do |p|
        p[:sub_category] = template.sub_category.upcase if template.sub_category.present?
      end
    end

    # Builds payload for edit (approved/rejected template at Meta).
    # Only components can change; name/language/category cannot.
    def self.edit_payload(template)
      {
        components: template.components
      }
    end

    # ── Per-send components (used when sending a template message) ─────────────

    # Builds the components array for send_template, given:
    #   template   — MessageTemplate record
    #   variables  — Hash of { component_type => [value, ...] }
    #                e.g. { "body" => ["Alice", "123"], "header" => ["https://..."] }
    #   header_media — optional override URL for header media
    def self.send_components(template, variables: {}, header_media: nil)
      components = []

      template.components.each do |comp|
        type = comp["type"]&.upcase

        case type
        when "HEADER"
          c = build_send_header(comp, variables["header"], header_media)
          components << c if c
        when "BODY"
          vals = variables["body"]&.map { |v| text_param(v) }
          next unless vals&.any?
          components << { type: "body", parameters: vals }
        when "BUTTONS"
          btns = build_send_buttons(comp, variables["buttons"])
          components.concat(btns)
        end
      end

      components
    end

    # A value is a plain string (positional templates) or
    # { "name" => "first_name", "text" => "Ali" } (named templates).
    private_class_method def self.text_param(value)
      if value.is_a?(Hash)
        h = value.stringify_keys
        { type: "text", parameter_name: h["name"], text: h["text"].to_s }.compact
      else
        { type: "text", text: value.to_s }
      end
    end

    private_class_method def self.build_send_header(comp, values, media_url)
      format = comp["format"]&.upcase

      case format
      when "TEXT"
        return nil unless values&.any?
        { type: "header", parameters: values.map { |v| text_param(v) } }
      when "IMAGE"
        url = media_url || values&.first
        return nil unless url
        { type: "header", parameters: [{ type: "image", image: { link: url } }] }
      when "VIDEO"
        url = media_url || values&.first
        return nil unless url
        { type: "header", parameters: [{ type: "video", video: { link: url } }] }
      when "DOCUMENT"
        url = media_url || values&.first
        return nil unless url
        { type: "header", parameters: [{ type: "document", document: { link: url } }] }
      when "LOCATION"
        loc = values&.first
        return nil unless loc.is_a?(Hash)
        { type: "header", parameters: [{ type: "location", location: loc }] }
      end
    end

    private_class_method def self.build_send_buttons(comp, button_values)
      return [] unless button_values.is_a?(Array)

      comp["buttons"]&.each_with_index&.filter_map do |btn, idx|
        val = button_values[idx]
        next unless val.present?

        type = btn["type"]&.upcase
        case type
        when "URL"
          { type: "button", sub_type: "url",        index: idx.to_s, parameters: [{ type: "text", text: val.to_s }] }
        when "COPY_CODE"
          { type: "button", sub_type: "COPY_CODE",  index: idx.to_s, parameters: [{ type: "coupon_code", coupon_code: val.to_s }] }
        when "QUICK_REPLY"
          { type: "button", sub_type: "quick_reply", index: idx.to_s, parameters: [{ type: "payload", payload: val.to_s }] }
        end
      end || []
    end
  end
end

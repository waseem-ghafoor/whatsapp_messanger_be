module Broadcasts
  # Turns a broadcast's variable mapping (template_params) into the concrete
  # values for one contact, in the shape Templates::PayloadBuilder expects.
  #
  # template_params:
  #   {
  #     "body"   => [{ "source" => "contact.name", "fallback" => "there" }, { "source" => "static", "value" => "20%" }],
  #     "header" => [ ...same entry shape... ],
  #     "header_media_url" => "https://cdn.example.com/promo.jpg",
  #     "buttons" => { "0" => { "source" => "static", "value" => "SUMMER20" } }
  #   }
  # Sources: static, contact.name, contact.first_name, contact.phone_number,
  #          contact.email, contact.custom_fields.<key>
  class VariableResolver
    SOURCES = %w[static contact.name contact.first_name contact.phone_number contact.email].freeze
    CUSTOM_FIELD_PREFIX = "contact.custom_fields.".freeze

    Result = Data.define(:variables, :header_media, :missing) do
      def ok? = missing.empty?
    end

    def self.valid_source?(source)
      SOURCES.include?(source.to_s) || source.to_s.start_with?(CUSTOM_FIELD_PREFIX)
    end

    def initialize(template, mapping)
      @requirements = TemplateVariables.call(template)
      @named        = template.parameter_format == "named"
      @mapping      = (mapping || {}).deep_stringify_keys
    end

    # Lists mapping problems that make the broadcast unsendable for everyone.
    def mapping_errors
      errors = []
      check_entries("body",   @requirements.body,        errors)
      check_entries("header", @requirements.header_text, errors)
      if @requirements.header_media? && @mapping["header_media_url"].to_s !~ %r{\Ahttps://}i
        errors << "Header #{@requirements.header_media} needs an https link"
      end
      @requirements.buttons.each do |idx, kind|
        entry = @mapping.dig("buttons", idx.to_s)
        errors << "Button #{idx + 1} (#{kind}) needs a value" unless entry_valid?(entry)
      end
      errors
    end

    def resolve(contact)
      missing = []
      variables = {
        "body"   => resolve_list("body",   @requirements.body,        contact, missing),
        "header" => resolve_list("header", @requirements.header_text, contact, missing)
      }
      if @requirements.buttons.any?
        variables["buttons"] = @requirements.buttons.keys.max.then { |max| Array.new(max + 1) }
        @requirements.buttons.each_key do |idx|
          value = value_for(@mapping.dig("buttons", idx.to_s), contact)
          value.blank? ? missing << "button #{idx + 1}" : variables["buttons"][idx] = value
        end
      end
      media = @requirements.header_media? ? @mapping["header_media_url"] : nil
      Result.new(variables: variables.compact_blank, header_media: media, missing: missing)
    end

    private

    def check_entries(section, names, errors)
      names.each_with_index do |name, i|
        entry = Array(@mapping[section])[i]
        errors << "#{section.capitalize} variable {{#{name}}} is not mapped" unless entry_valid?(entry)
      end
    end

    def entry_valid?(entry)
      return false unless entry.is_a?(Hash) && self.class.valid_source?(entry["source"])
      entry["source"] != "static" || entry["value"].present?
    end

    def resolve_list(section, names, contact, missing)
      names.each_with_index.map do |name, i|
        value = value_for(Array(@mapping[section])[i], contact)
        missing << "{{#{name}}}" if value.blank?
        @named ? { "name" => name, "text" => value.to_s } : value.to_s
      end
    end

    def value_for(entry, contact)
      return nil unless entry.is_a?(Hash)

      raw = case entry["source"].to_s
      when "static"             then entry["value"]
      when "contact.name"       then contact.name
      when "contact.first_name" then contact.name.to_s.split.first
      when "contact.phone_number" then contact.phone_number
      when "contact.email"      then contact.email
      when /\A#{Regexp.escape(CUSTOM_FIELD_PREFIX)}(.+)\z/ then (contact.custom_fields || {})[$1]
      end
      raw.presence&.to_s&.strip.presence || entry["fallback"].presence
    end
  end
end

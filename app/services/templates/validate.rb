module Templates
  # Validates a components array against Meta's template rules.
  # Returns an array of error strings (empty = valid).
  #
  # Usage:
  #   errors = Templates::Validate.call(components, category: "marketing", parameter_format: "positional")
  #   raise errors.join(", ") if errors.any?
  class Validate
    # Buttons per type
    MAX_QUICK_REPLY   = 10
    MAX_URL_BUTTONS   = 2
    MAX_PHONE_BUTTONS = 1
    MAX_COPY_CODE     = 1
    MAX_TOTAL_BUTTONS = 10

    HEADER_TYPES      = %w[TEXT IMAGE VIDEO DOCUMENT LOCATION].freeze
    BUTTON_TYPES      = %w[QUICK_REPLY URL PHONE_NUMBER COPY_CODE FLOW VOICE_CALL].freeze

    def self.call(components, category: nil, parameter_format: "positional")
      new(components, category: category, parameter_format: parameter_format).call
    end

    def initialize(components, category:, parameter_format:)
      @components       = Array(components)
      @category         = category.to_s.downcase
      @parameter_format = parameter_format.to_s
      @errors           = []
    end

    def call
      header  = find_component("HEADER")
      body    = find_component("BODY")
      footer  = find_component("FOOTER")
      buttons = find_component("BUTTONS")

      validate_header(header)         if header
      validate_body(body)             if body
      validate_footer(footer)         if footer
      validate_buttons(buttons)       if buttons
      validate_body_required(body)
      validate_carousel             if find_component("CAROUSEL")

      @errors
    end

    private

    def find_component(type)
      @components.find { |c| c["type"]&.upcase == type }
    end

    def validate_header(header)
      format = header["format"]&.upcase
      unless HEADER_TYPES.include?(format)
        @errors << "Header format must be one of: #{HEADER_TYPES.join(', ')}"
        return
      end

      if format == "TEXT"
        text = header.dig("text") || header.dig("example", "header_text", 0) || ""
        @errors << "Header text must be ≤60 characters" if text.length > 60
        variables = extract_variables(text)
        @errors << "Header text may contain at most 1 variable" if variables.length > 1
        variables.each { |v| validate_variable_format(v, "header") }
      elsif %w[IMAGE VIDEO DOCUMENT].include?(format)
        # Must have an example handle (required by Meta for review)
        examples = header.dig("example", "header_handle")
        @errors << "Header #{format.downcase} must include an example handle (upload media first)" if examples.blank?
      end
    end

    def validate_body(body)
      text = body["text"].to_s
      @errors << "Body text must be ≤1024 characters" if text.length > 1024
      @errors << "Body text cannot be blank" if text.blank?

      variables = extract_variables(text)
      validate_variable_sequence(variables, "body")
      validate_variable_examples(body, variables, "body")

      @errors << "Body text cannot start with a variable" if text.match?(/\A\{\{/)
      @errors << "Body text cannot end with a variable"   if text.match?(/\}\}\z/)
      @errors << "Body text cannot have two consecutive variables" if text.match?(/\}\}\s*\{\{/)
    end

    def validate_footer(footer)
      text = footer["text"].to_s
      @errors << "Footer text must be ≤60 characters" if text.length > 60
      @errors << "Footer text may not contain variables" if extract_variables(text).any?
    end

    def validate_body_required(body)
      @errors << "A BODY component is required" unless body
    end

    def validate_buttons(buttons)
      btns = Array(buttons["buttons"])
      @errors << "Maximum #{MAX_TOTAL_BUTTONS} buttons allowed" if btns.length > MAX_TOTAL_BUTTONS

      types_count = Hash.new(0)
      btns.each do |btn|
        type = btn["type"]&.upcase
        types_count[type] += 1
        validate_single_button(btn, type)
      end

      @errors << "Maximum #{MAX_URL_BUTTONS} URL buttons allowed"           if types_count["URL"].to_i > MAX_URL_BUTTONS
      @errors << "Maximum #{MAX_PHONE_BUTTONS} PHONE_NUMBER button allowed" if types_count["PHONE_NUMBER"].to_i > MAX_PHONE_BUTTONS
      @errors << "Maximum #{MAX_COPY_CODE} COPY_CODE button allowed"        if types_count["COPY_CODE"].to_i > MAX_COPY_CODE

      unless BUTTON_TYPES.any? { |t| btns.map { |b| b["type"]&.upcase }.include?(t) } || btns.empty?
        @errors << "Button type must be one of: #{BUTTON_TYPES.join(', ')}"
      end
    end

    def validate_single_button(btn, type)
      case type
      when "URL"
        url = btn["url"].to_s
        @errors << "URL button must have a url" if url.blank?
        # Dynamic variable must be at end only
        vars = extract_variables(url)
        if vars.any? && !url.match?(/\{\{1\}\}\z/)
          @errors << "URL button dynamic variable must appear only at the end of the URL"
        end
        @errors << "URL button text must be ≤25 characters"  if btn["text"].to_s.length > 25
      when "PHONE_NUMBER"
        @errors << "PHONE_NUMBER button requires a phone_number" if btn["phone_number"].blank?
        @errors << "PHONE_NUMBER button text must be ≤25 characters" if btn["text"].to_s.length > 25
      when "QUICK_REPLY"
        @errors << "QUICK_REPLY button text must be ≤25 characters" if btn["text"].to_s.length > 25
      when "COPY_CODE"
        # example value required
        @errors << "COPY_CODE button must have an example coupon_code" if btn.dig("example", 0).blank?
      when nil
        @errors << "Button is missing a type"
      end
    end

    def validate_carousel
      carousel = find_component("CAROUSEL")
      cards    = Array(carousel["cards"])
      count    = cards.length

      @errors << "Carousel must have 2–10 cards (got #{count})" unless count.between?(2, 10)
      return if count.zero?

      # All cards must have same structure
      first_has_header_type = cards.first&.dig("components")&.find { |c| c["type"] == "HEADER" }&.dig("format")
      cards.each_with_index do |card, idx|
        header = card.dig("components")&.find { |c| c["type"] == "HEADER" }
        @errors << "Carousel card #{idx + 1} must have a header" unless header
        type = header&.dig("format")&.upcase
        if first_has_header_type && type != first_has_header_type
          @errors << "All carousel cards must use the same header format"
        end
      end
    end

    # ── Variable helpers ───────────────────────────────────────────────────────

    def extract_variables(text)
      text.scan(/\{\{([^}]+)\}\}/).flatten
    end

    def validate_variable_format(var, location)
      if @parameter_format == "positional"
        @errors << "#{location.capitalize} variable {{#{var}}} must be a positive integer (e.g. {{1}})" unless var.match?(/\A\d+\z/)
      else
        @errors << "#{location.capitalize} variable {{#{var}}} must be snake_case" unless var.match?(/\A[a-z][a-z0-9_]*\z/)
      end
    end

    def validate_variable_sequence(variables, location)
      variables.each { |v| validate_variable_format(v, location) }

      if @parameter_format == "positional"
        indices = variables.map(&:to_i).sort
        expected = (1..indices.last.to_i).to_a
        unless indices == expected
          @errors << "#{location.capitalize} positional variables must be sequential starting at 1 (e.g. {{1}}, {{2}})"
        end
      else
        seen = []
        variables.each do |v|
          @errors << "Named variable {{#{v}}} used more than once in #{location}" if seen.include?(v)
          seen << v
        end
      end
    end

    def validate_variable_examples(component, variables, location)
      return if variables.empty?

      examples = component.dig("example", "body_text", 0)&.to_a || []
      return if examples.length >= variables.length

      @errors << "#{location.capitalize} has #{variables.length} variable(s) but only #{examples.length} example value(s) provided. Meta requires example values for every variable."
    end
  end
end

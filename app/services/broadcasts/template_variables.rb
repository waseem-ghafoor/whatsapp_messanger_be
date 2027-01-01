module Broadcasts
  # Reads a MessageTemplate's components and lists the values a send needs:
  # body/header text placeholders, a header media link, and dynamic buttons.
  class TemplateVariables
    PLACEHOLDER_RE = /\{\{\s*([A-Za-z0-9_]+)\s*\}\}/
    MEDIA_FORMATS  = %w[IMAGE VIDEO DOCUMENT].freeze
    SUPPORTED_COMPONENTS = %w[HEADER BODY FOOTER BUTTONS].freeze

    Requirements = Data.define(:header_text, :header_media, :body, :buttons, :unsupported) do
      def header_media? = header_media.present?
    end

    def self.call(template)
      new(template).call
    end

    def initialize(template)
      @components = Array(template.components)
    end

    def call
      header = find("HEADER")
      body   = find("BODY")
      btns   = find("BUTTONS")

      header_format = header&.dig("format")&.upcase
      Requirements.new(
        header_text:  header_format == "TEXT" ? placeholders(header["text"]) : [],
        header_media: MEDIA_FORMATS.include?(header_format) ? header_format.downcase : nil,
        body:         placeholders(body&.dig("text")),
        buttons:      dynamic_buttons(btns),
        unsupported:  @components.map { |c| c["type"].to_s.upcase }.uniq - SUPPORTED_COMPONENTS
      )
    end

    private

    def find(type)
      @components.find { |c| c["type"].to_s.upcase == type }
    end

    # Positional {{1}} {{2}} come back sorted by number; named in text order.
    def placeholders(text)
      names = text.to_s.scan(PLACEHOLDER_RE).flatten.uniq
      names.all? { |n| n.match?(/\A\d+\z/) } ? names.sort_by(&:to_i) : names
    end

    # { index => "url" | "copy_code" } for buttons that take a value per send.
    def dynamic_buttons(comp)
      return {} unless comp

      Array(comp["buttons"]).each_with_index.each_with_object({}) do |(btn, idx), acc|
        case btn["type"].to_s.upcase
        when "URL"       then acc[idx] = "url" if btn["url"].to_s.match?(PLACEHOLDER_RE)
        when "COPY_CODE" then acc[idx] = "copy_code"
        end
      end
    end
  end
end

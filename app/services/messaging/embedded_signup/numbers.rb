module Messaging
  class EmbeddedSignup
    # Lists the WABAs a Meta user token was granted in the signup popup, and
    # every WhatsApp phone number on them. Used when the popup didn't report
    # which number was picked (so the customer chooses instead of us guessing)
    # and to offer the WABAs a new number can be added to. Best-effort: a WABA
    # that fails to load is skipped.
    class Numbers
      WABA_SCOPES = %w[whatsapp_business_management whatsapp_business_messaging].freeze
      TEST_NAME   = "Test Number".freeze

      # => [{ waba_id:, waba_name:, phone_number_id:, display_phone_number:, verified_name:, test_number: }]
      def self.call(access_token:)
        new(access_token).numbers
      end

      # => { wabas: [{ waba_id:, waba_name: }], numbers: [...as above] }
      def self.listing(access_token:)
        lister = new(access_token)
        { wabas: lister.wabas, numbers: lister.numbers }
      end

      def initialize(access_token)
        @token = access_token
      end

      def wabas
        @wabas ||= waba_ids.map { |id| { waba_id: id, waba_name: waba_name(id) } }
      rescue StandardError => e
        Rails.logger.warn("[EmbeddedSignup] WABA listing raised #{e.class}: #{e.message}")
        @wabas = []
      end

      def numbers
        @numbers ||= wabas.flat_map { |w| numbers_for(w) }
      end

      private

      def waba_ids
        app_token = "#{ENV.fetch('META_APP_ID')}|#{ENV.fetch('META_APP_SECRET')}"
        debug  = Graph.get("/debug_token", { input_token: @token }, app_token)
        scopes = Array(debug.dig("data", "granular_scopes"))
        ids = scopes.select { |s| WABA_SCOPES.include?(s["scope"]) }
                    .flat_map { |s| Array(s["target_ids"]) }
                    .map(&:to_s).reject(&:blank?).uniq
        Rails.logger.warn("[EmbeddedSignup] no WABA in token error=#{debug['error'].inspect} granular_scopes=#{scopes.inspect}") if ids.empty?
        ids
      end

      def waba_name(waba_id)
        Graph.get("/#{waba_id}", { fields: "name" }, @token)["name"].to_s
      rescue StandardError
        ""
      end

      def numbers_for(waba)
        waba_id = waba[:waba_id]
        body    = Graph.get("/#{waba_id}/phone_numbers", { fields: "id,display_phone_number,verified_name" }, @token)
        Rails.logger.warn("[EmbeddedSignup] no phone numbers on WABA #{waba_id}: #{body.inspect}") if Array(body["data"]).empty?

        Array(body["data"]).filter_map do |n|
          next if n["id"].blank?

          {
            waba_id:              waba_id,
            waba_name:            waba[:waba_name],
            phone_number_id:      n["id"].to_s,
            display_phone_number: n["display_phone_number"].to_s,
            verified_name:        n["verified_name"].to_s,
            test_number:          test_number?(n)
          }
        end
      rescue StandardError => e
        Rails.logger.warn("[EmbeddedSignup] listing WABA #{waba_id} raised #{e.class}: #{e.message}")
        []
      end

      # Meta gives every developer app a "Test Number" on a +1 555 number.
      def test_number?(number)
        number["verified_name"] == TEST_NAME || number["display_phone_number"].to_s.gsub(/\D/, "").start_with?("1555")
      end
    end
  end
end

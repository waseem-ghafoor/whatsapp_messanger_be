require "net/http"
require "json"

module Recaptcha
  # Checks a Google reCAPTCHA v3 (invisible, score-based) token on the sign-in,
  # sign-up, forgot-password, public booking and admin sign-in requests. Its keys are separate
  # from the v2 checkbox ones lead forms use (see Verifier): Google issues them
  # per type.
  #
  # Only runs in production, and only once RECAPTCHA_V3_SECRET_KEY is set. Once
  # on, a missing, bad or low-scoring token is refused, but Google being
  # unreachable lets the request through: an outage there shouldn't lock
  # everyone out of their accounts or stop customers booking.
  class ScoreVerifier
    VERIFY_URI = URI("https://www.google.com/recaptcha/api/siteverify").freeze
    DEFAULT_MIN_SCORE = 0.5
    TIMEOUT_SECONDS = 3

    def self.enabled?
      production? && secret.present?
    end

    def self.production?
      Rails.env.production?
    end

    def self.passed?(token, action:, ip: nil)
      return true unless enabled?
      return false if token.blank?

      response = post(token, ip)
      return unavailable("HTTP #{response.code}") unless response.is_a?(Net::HTTPSuccess)

      result = JSON.parse(response.body)
      result["success"] == true && result["action"] == action && result["score"].to_f >= min_score
    rescue StandardError => e
      unavailable(e.class.name)
    end

    def self.secret
      ENV["RECAPTCHA_V3_SECRET_KEY"]
    end
    private_class_method :secret

    def self.min_score
      ENV.fetch("RECAPTCHA_V3_MIN_SCORE", DEFAULT_MIN_SCORE).to_f
    end
    private_class_method :min_score

    def self.post(token, ip)
      request = Net::HTTP::Post.new(VERIFY_URI)
      request.set_form_data({ "secret" => secret, "response" => token, "remoteip" => ip }.compact)
      Net::HTTP.start(VERIFY_URI.host, VERIFY_URI.port, use_ssl: true, open_timeout: TIMEOUT_SECONDS, read_timeout: TIMEOUT_SECONDS) do |http|
        http.request(request)
      end
    end
    private_class_method :post

    def self.unavailable(reason)
      Rails.logger.error("[recaptcha] couldn't verify a token, letting the request through: #{reason}")
      true
    end
    private_class_method :unavailable
  end
end

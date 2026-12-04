class ApiToken < ApplicationRecord
  VALID_SCOPES = %w[
    messages:read messages:write
    conversations:read
    webhooks:manage
    accounts:read accounts:write
  ].freeze
  DEFAULT_SCOPES = %w[messages:read messages:write].freeze

  # Throttle last_used_at updates to at most once per minute per token
  LAST_USED_THROTTLE = 60.seconds

  belongs_to :api_application

  validates :token_digest, presence: true, uniqueness: true
  validates :token_prefix, presence: true
  validate  :scopes_are_valid

  def self.generate
    env_prefix = Rails.env.production? ? "live" : "test"
    raw     = "pi_wa_#{env_prefix}_#{SecureRandom.urlsafe_base64(32)}"
    digest  = Digest::SHA256.hexdigest(raw)
    prefix  = raw.first(12)
    new_token = new(token_digest: digest, token_prefix: prefix, scopes: DEFAULT_SCOPES)
    [ new_token, raw ]
  end

  def self.authenticate(raw_token)
    digest = Digest::SHA256.hexdigest(raw_token.to_s)
    find_by(token_digest: digest)
  end

  def active?
    revoked_at.nil? && (expires_at.nil? || expires_at.future?)
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def allows?(scope)
    scopes.include?(scope.to_s)
  end

  def touch_last_used!
    return if last_used_at && last_used_at > LAST_USED_THROTTLE.ago
    update_column(:last_used_at, Time.current)
  end

  private

  def scopes_are_valid
    invalid = Array(scopes) - VALID_SCOPES
    errors.add(:scopes, "contains unknown scope(s): #{invalid.join(', ')}") if invalid.any?
  end
end

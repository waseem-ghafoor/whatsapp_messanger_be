class ApiWebhook < ApplicationRecord
  VALID_EVENTS  = %w[message.received message.sent message.delivered message.read message.failed].freeze
  VALID_STATUSES = %w[active disabled failing].freeze

  FAILING_THRESHOLD  = 5
  DISABLED_THRESHOLD = 20

  belongs_to :api_application
  has_many   :api_webhook_deliveries, dependent: :destroy

  encrypts :secret

  enum :status, { active: "active", disabled: "disabled", failing: "failing" }

  validates :url,    presence: true
  validates :secret, presence: true
  validates :status, inclusion: { in: VALID_STATUSES }
  validate  :events_are_valid
  validate  :url_scheme_valid

  def self.generate_secret
    "whsec_#{SecureRandom.hex(32)}"
  end

  def subscribed_to?(event_type)
    events.include?(event_type.to_s)
  end

  def record_success!
    update!(
      status:               :active,
      consecutive_failures: 0,
      last_delivery_at:     Time.current,
      last_success_at:      Time.current
    )
  end

  def record_failure!
    new_count = consecutive_failures + 1
    new_status = if new_count >= DISABLED_THRESHOLD
                   :disabled
    elsif new_count >= FAILING_THRESHOLD
                   :failing
    else
                   status
    end

    update!(
      consecutive_failures: new_count,
      status:               new_status,
      last_delivery_at:     Time.current,
      last_failure_at:      Time.current
    )
  end

  private

  def events_are_valid
    invalid = Array(events) - VALID_EVENTS
    errors.add(:events, "contains unknown event(s): #{invalid.join(', ')}") if invalid.any?
  end

  def url_scheme_valid
    return if url.blank?
    uri = URI.parse(url)
    unless uri.scheme == "https" || (Rails.env.development? && uri.scheme == "http" && uri.host == "localhost")
      errors.add(:url, "must use https://")
    end
  rescue URI::InvalidURIError
    errors.add(:url, "is not a valid URL")
  end
end

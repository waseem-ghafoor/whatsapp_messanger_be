class ApiWebhookDelivery < ApplicationRecord
  VALID_STATUSES = %w[pending delivered failed exhausted].freeze
  MAX_RESPONSE_BODY_LENGTH = 1024

  belongs_to :webhook_event
  belongs_to :api_webhook

  enum :status, { pending: "pending", delivered: "delivered", failed: "failed", exhausted: "exhausted" }

  validates :status, inclusion: { in: VALID_STATUSES }

  def mark_delivered!(response_status:, response_body:)
    update!(
      status:          :delivered,
      attempts:        attempts + 1,
      response_status: response_status,
      response_body:   response_body.to_s.truncate(MAX_RESPONSE_BODY_LENGTH),
      delivered_at:    Time.current,
      last_attempt_at: Time.current
    )
    api_webhook.record_success!
  end

  def mark_failed!(error_message: nil, response_status: nil, response_body: nil)
    update!(
      status:          :failed,
      attempts:        attempts + 1,
      response_status: response_status,
      response_body:   response_body.to_s.truncate(MAX_RESPONSE_BODY_LENGTH),
      error_message:   error_message,
      failed_at:       Time.current,
      last_attempt_at: Time.current
    )
    api_webhook.record_failure!
  end

  def schedule_retry!(delay_seconds:)
    update!(
      attempts:        attempts + 1,
      next_retry_at:   delay_seconds.seconds.from_now,
      last_attempt_at: Time.current
    )
    api_webhook.record_failure!
  end

  def mark_exhausted!
    update!(status: :exhausted, last_attempt_at: Time.current)
    api_webhook.record_failure!
  end
end

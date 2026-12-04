class ProviderWebhookEvent < ApplicationRecord
  belongs_to :messaging_account, optional: true

  enum :status, { pending: "pending", processed: "processed", ignored: "ignored", failed: "failed" }

  validates :provider,    presence: true
  validates :received_at, presence: true

  scope :stale, -> { where("received_at < ?", 30.days.ago) }
end

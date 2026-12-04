class BroadcastRecipient < ApplicationRecord
  belongs_to :broadcast
  belongs_to :contact
  belongs_to :message, optional: true

  STATUSES = %w[pending sent failed].freeze

  enum :status, { pending: "pending", sent: "sent", failed: "failed" }

  validates :status, inclusion: { in: STATUSES }
end

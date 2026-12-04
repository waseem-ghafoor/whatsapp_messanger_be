class ScheduledMessage < ApplicationRecord
  belongs_to :conversation
  belongs_to :user

  STATUSES = %w[pending sent cancelled failed].freeze

  enum :status, {
    pending: "pending",
    sent: "sent",
    cancelled: "cancelled",
    failed: "failed"
  }

  validates :body, presence: true
  validates :scheduled_at, presence: true
  validate :scheduled_at_in_future, on: :create

  scope :pending_to_send, -> { pending.where("scheduled_at <= ?", Time.current) }

  def owned_by?(org)
    conversation.owned_by?(org)
  end

  private

  def scheduled_at_in_future
    errors.add(:scheduled_at, "must be in the future") if scheduled_at.present? && scheduled_at <= Time.current
  end
end

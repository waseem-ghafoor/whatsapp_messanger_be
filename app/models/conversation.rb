class Conversation < ApplicationRecord
  include PgSearch::Model

  belongs_to :messaging_account
  belongs_to :contact, optional: true
  belongs_to :assigned_user, class_name: "User", optional: true
  belongs_to :sla_policy, optional: true
  has_many   :messages, dependent: :destroy
  has_many   :internal_notes, dependent: :destroy
  has_many   :scheduled_messages, dependent: :destroy
  has_many   :labelings, as: :labelable, dependent: :destroy
  has_many   :labels, through: :labelings

  delegate :user,         to: :messaging_account
  delegate :organization, to: :messaging_account

  PRIORITIES = %w[low normal high urgent].freeze

  enum :status, {
    open: "open",
    pending: "pending",
    resolved: "resolved",
    snoozed: "snoozed",
    archived: "archived"
  }

  enum :priority, {
    low: "low",
    normal: "normal",
    high: "high",
    urgent: "urgent"
  }

  pg_search_scope :search_contact,
    against: [ :contact_phone_number, :contact_name ],
    using: { tsearch: { prefix: true } }

  validates :contact_phone_number, presence: true

  scope :for_owner, ->(org) {
    joins(:messaging_account).where(messaging_accounts: { organization: org })
  }
  scope :assigned_to, ->(user) { where(assigned_user: user) }
  scope :unassigned, -> { where(assigned_user_id: nil) }
  scope :with_label, ->(label_id) {
    joins(:labelings).where(labelings: { label_id: label_id })
  }

  # Channels whose webhooks carry only an opaque id; the profile is looked up.
  PROFILE_LOOKUP_PROVIDERS = %w[meta_messenger meta_instagram].freeze
  PROFILE_TTL = 24.hours # Meta's profile_pic URLs are signed and expire.

  def contact_avatar_url
    metadata["contact_avatar_url"]
  end

  def contact_profile_lookup?
    PROFILE_LOOKUP_PROVIDERS.include?(messaging_account.provider)
  end

  def contact_profile_stale?
    return false unless contact_profile_lookup?

    fetched = metadata["contact_profile_fetched_at"]
    fetched.blank? || Time.zone.parse(fetched) < PROFILE_TTL.ago
  end

  def owned_by?(org)
    messaging_account.owned_by?(org)
  end

  def touch_last_message!(message)
    attrs = { last_message_at: message.created_at }
    attrs[:last_inbound_at] = message.created_at if message.inbound?
    if first_response_at.nil? && message.outbound?
      attrs[:first_response_at] = message.created_at
    end
    update!(attrs)
  end

  def resolve!
    update!(status: :resolved, resolved_at: Time.current)
  end

  def reopen!
    update!(status: :open, resolved_at: nil)
  end

  def snooze_until!(time)
    update!(status: :snoozed, snoozed_until: time)
  end
end

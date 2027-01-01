class Conversation < ApplicationRecord
  include PgSearch::Model

  belongs_to :messaging_account
  belongs_to :contact, optional: true
  belongs_to :assigned_user, class_name: "User", optional: true
  belongs_to :team, optional: true
  belongs_to :sla_policy, optional: true
  has_many   :messages, dependent: :destroy
  has_many   :status_events, class_name: "ConversationStatusEvent", dependent: :destroy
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

  REALTIME_ATTRIBUTES = %w[status snoozed_until priority assigned_user_id team_id contact_name metadata].freeze

  after_update_commit -> { Realtime.conversation_changed(self) },
                      if: -> { saved_changes.keys.intersect?(REALTIME_ATTRIBUTES) }

  validates :contact_phone_number, presence: true
  validate :assignees_belong_to_organization

  scope :for_owner, ->(org) {
    joins(:messaging_account).where(messaging_accounts: { organization: org })
  }
  scope :assigned_to, ->(user) { where(assigned_user: user) }
  scope :for_team, ->(team_id) { where(team_id: team_id) }
  scope :unassigned, -> { where(assigned_user_id: nil) }
  scope :with_label, ->(label_id) {
    joins(:labelings).where(labelings: { label_id: label_id })
  }

  # The conversation with a contact. WhatsApp webhooks give phone numbers
  # without the "+" that sending uses, so both spellings are the same contact.
  # If both exist, the one the customer last wrote in wins.
  def self.for_contact(account, contact_id)
    ids = [ contact_id.to_s ]
    ids = [ ids.first.delete_prefix("+"), "+#{ids.first.delete_prefix('+')}" ] if account.whatsapp?
    where(messaging_account: account, contact_phone_number: ids)
      .order(Arel.sql("last_inbound_at DESC NULLS LAST"), :created_at).first
  end

  def self.for_contact!(account, contact_id)
    for_contact(account, contact_id) ||
      find_or_create_by!(messaging_account: account, contact_phone_number: contact_id)
  end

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

  def assignees_belong_to_organization
    org_id = messaging_account&.organization_id
    return unless org_id

    if assigned_user_id.present? && !Membership.exists?(organization_id: org_id, user_id: assigned_user_id)
      errors.add(:assigned_user, "is not a member of this organization")
    end
    if team_id.present? && !Team.exists?(id: team_id, organization_id: org_id)
      errors.add(:team, "does not belong to this organization")
    end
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

  def resolve!(by: nil)
    change_status!(:resolved, by: by)
  end

  def reopen!(by: nil, reason: nil)
    change_status!(:open, by: by, reason: reason)
  end

  def snooze_until!(time, by: nil)
    change_status!(:snoozed, by: by, snoozed_until: time)
  end

  # Single entry point for status transitions: keeps resolved_at/snoozed_until
  # consistent and records who/when as a ConversationStatusEvent.
  def change_status!(new_status, by: nil, snoozed_until: nil, reason: nil)
    new_status = new_status.to_s
    old_status = status
    return self if old_status == new_status && (new_status != "snoozed" || self.snoozed_until == snoozed_until)

    transaction do
      update!(
        status:        new_status,
        resolved_at:   new_status == "resolved" ? Time.current : nil,
        snoozed_until: new_status == "snoozed" ? snoozed_until : nil
      )
      status_events.create!(user: by, from_status: old_status, to_status: new_status,
                            reason: reason, snoozed_until: self.snoozed_until)
    end
    self
  end

  # Customer wrote in: anything but open (and archived) goes back to open.
  def reopen_for_inbound!
    return unless resolved? || snoozed? || pending?
    reopen!(reason: "inbound_message")
  end

  def self.reopen_due_snoozed!
    where(status: "snoozed").where("snoozed_until <= ?", Time.current).find_each do |c|
      c.reopen!(reason: "snooze_expired")
    end
  end
end

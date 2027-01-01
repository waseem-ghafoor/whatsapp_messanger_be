class Message < ApplicationRecord
  belongs_to :conversation
  belongs_to :messaging_account
  has_one :message_medium, dependent: :destroy
  has_one :broadcast_recipient, dependent: :nullify

  after_update_commit :sync_broadcast_recipient, if: :saved_change_to_status?
  after_commit :push_realtime, on: %i[create update]

  # Set while importing old messages, so browsers aren't told about each one.
  attr_accessor :skip_realtime

  MEDIA_TYPES = %w[image audio video document].freeze

  enum :direction,     { inbound: "inbound", outbound: "outbound" }
  enum :status,        { pending: "pending", sent: "sent", delivered: "delivered", read: "read", failed: "failed", received: "received" }
  enum :message_type,  {
    text: "text", image: "image", audio: "audio", video: "video",
    document: "document", sticker: "sticker", location: "location",
    contacts: "contacts", reaction: "reaction", interactive: "interactive",
    template: "template", unsupported: "unsupported"
  }

  STATUS_RANK = { "pending" => 0, "sent" => 1, "delivered" => 2, "read" => 3 }.freeze

  validates :body, presence: true, if: :text?
  validates :direction, presence: true
  validates :provider,  presence: true

  def apply_status!(new_status, occurred_at:, error: nil)
    new_status = new_status.to_s

    if new_status == "failed"
      return if failed?
      self.error_code    = error[:code]    if error&.key?(:code)
      self.error_message = error[:message] if error&.key?(:message)
      self.failed_at     = occurred_at
      update_column_or_save(new_status)
      return
    end

    current_rank = STATUS_RANK[status.to_s]
    new_rank     = STATUS_RANK[new_status]
    return unless new_rank && new_rank > current_rank.to_i

    timestamp_col = "#{new_status}_at"
    self[timestamp_col] = occurred_at if has_attribute?(timestamp_col)
    update_column_or_save(new_status)
  end

  def sanitized_payload
    payload.except("credentials", "access_token", "token")
  end

  private

  # Inbound messages are pushed by ProcessInboundEvent instead, once their
  # media and the conversation's unread count are saved too.
  def push_realtime
    return if skip_realtime

    Realtime.message_changed(self) if previously_new_record? ? outbound? : saved_change_to_status?
  end

  def sync_broadcast_recipient
    broadcast_recipient&.sync_from_message!(self)
  end

  def update_column_or_save(new_status)
    self.status = new_status
    if persisted?
      save!
    end
  end
end

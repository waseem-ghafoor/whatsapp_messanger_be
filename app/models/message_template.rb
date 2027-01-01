class MessageTemplate < ApplicationRecord
  belongs_to :messaging_account
  belongs_to :organization, optional: true
  belongs_to :created_by, class_name: "User", optional: true

  STATUSES = %w[
    draft pending approved rejected
    paused disabled in_appeal limit_exceeded
    pending_deletion deleted
  ].freeze

  CATEGORIES = %w[marketing utility authentication].freeze
  PARAMETER_FORMATS = %w[positional named].freeze

  QUALITY_SCORES = %w[GREEN YELLOW RED UNKNOWN].freeze

  validates :name,             presence: true,
                               format: { with: /\A[a-z0-9_]{1,512}\z/, message: "must be lowercase letters, digits, or underscores (1–512 chars)" }
  validates :language,         presence: true
  validates :status,           inclusion: { in: STATUSES }, allow_nil: true
  validates :category,         inclusion: { in: CATEGORIES }, allow_nil: true
  validates :parameter_format, inclusion: { in: PARAMETER_FORMATS }

  scope :for_account, ->(account) { where(messaging_account: account) }
  scope :for_org,     ->(org)     { joins(:messaging_account).where(messaging_accounts: { organization: org }) }
  scope :approved,    ->          { where(status: "approved") }
  scope :usable,      ->          { where(status: %w[approved]) }

  # Can a connected user still edit locally (not yet submitted to Meta)?
  def draft?
    status == "draft"
  end

  def approved?
    status == "approved"
  end

  def rejected?
    status == "rejected"
  end

  # Approved templates can be edited once per 24 h, 10 times per 30 days
  def editable_at_meta?
    return true unless approved?
    last_edited_at.nil? || last_edited_at < 24.hours.ago
  end

  def edit_limit_reached?
    approved? && edit_count_30d.to_i >= 10
  end
end

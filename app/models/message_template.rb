class MessageTemplate < ApplicationRecord
  belongs_to :messaging_account
  belongs_to :organization, optional: true

  STATUSES = %w[pending approved rejected].freeze
  CATEGORIES = %w[marketing utility authentication].freeze

  validates :name,     presence: true
  validates :language, presence: true
  validates :status,   inclusion: { in: STATUSES }, allow_nil: true
  validates :category, inclusion: { in: CATEGORIES }, allow_nil: true

  scope :for_account, ->(account) { where(messaging_account: account) }
  scope :for_org, ->(org) { joins(:messaging_account).where(messaging_accounts: { organization: org }) }
  scope :approved, -> { where(status: "approved") }
end

class Label < ApplicationRecord
  belongs_to :organization
  has_many :labelings, dependent: :destroy
  has_many :conversations, through: :labelings, source: :labelable, source_type: "Conversation"
  has_many :contacts, through: :labelings, source: :labelable, source_type: "Contact"

  validates :name, presence: true
  validates :name, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :color, format: { with: /\A#[0-9a-fA-F]{6}\z/, message: "must be a hex color" }

  scope :for_org, ->(org) { where(organization: org) }

  def owned_by?(org)
    organization_id == org.id
  end
end

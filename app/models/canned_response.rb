class CannedResponse < ApplicationRecord
  belongs_to :organization

  validates :shortcut, presence: true
  validates :name, presence: true
  validates :body, presence: true
  validates :shortcut, uniqueness: { scope: :organization_id, case_sensitive: false }

  scope :for_org, ->(org) { where(organization: org) }
  scope :search_by_shortcut, ->(q) { where("shortcut ILIKE ? OR name ILIKE ?", "%#{q}%", "%#{q}%") }

  def owned_by?(org)
    organization_id == org.id
  end
end

class Contact < ApplicationRecord
  include PgSearch::Model

  belongs_to :organization
  has_many :conversations, dependent: :nullify
  has_many :labelings, as: :labelable, dependent: :destroy
  has_many :labels, through: :labelings
  has_many :broadcast_recipients, dependent: :destroy

  pg_search_scope :search_by_name_or_phone,
    against: [ :name, :phone_number, :email ],
    using: { tsearch: { prefix: true } }

  validates :phone_number, presence: true
  validates :phone_number, uniqueness: { scope: :organization_id }
  validates :opted_in, inclusion: { in: [ true, false ] }

  scope :opted_in_only, -> { where(opted_in: true) }
  scope :for_org, ->(org) { where(organization: org) }

  def opt_out!
    update!(opted_in: false, opted_out_at: Time.current)
  end

  def opt_in!
    update!(opted_in: true, opted_out_at: nil)
  end

  def owned_by?(org)
    organization_id == org.id
  end
end

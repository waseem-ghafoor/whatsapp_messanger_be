class Organization < ApplicationRecord
  has_many :memberships,       dependent: :destroy
  has_many :users,             through: :memberships
  has_many :messaging_accounts
  has_many :api_applications
  has_many :contacts,          dependent: :destroy
  has_many :labels,            dependent: :destroy
  has_many :canned_responses,  dependent: :destroy
  has_many :teams,             dependent: :destroy
  has_many :routing_rules,     dependent: :destroy
  has_many :sla_policies,      dependent: :destroy
  has_many :broadcasts,        dependent: :destroy

  validates :name, presence: true

  # True when this org was auto-created for a single user at sign-up.
  def personal?
    name.start_with?("Personal — ")
  end
end

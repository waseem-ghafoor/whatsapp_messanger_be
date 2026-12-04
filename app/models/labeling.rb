class Labeling < ApplicationRecord
  belongs_to :label
  belongs_to :labelable, polymorphic: true

  validates :label_id, uniqueness: { scope: [ :labelable_type, :labelable_id ] }
end

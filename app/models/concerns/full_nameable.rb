module FullNameable
  extend ActiveSupport::Concern

  def full_name
    [ first_name, last_name ].map(&:presence).compact.join(" ")
  end
end

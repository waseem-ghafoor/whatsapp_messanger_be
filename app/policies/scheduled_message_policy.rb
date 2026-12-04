class ScheduledMessagePolicy < ApplicationPolicy
  def index?   = true
  def create?  = !viewer?
  def destroy? = !viewer?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.joins(:conversation).merge(Conversation.for_owner(user.organization))
    end
  end

  private

  def viewer?
    user.viewer?
  end
end

class InternalNotePolicy < ApplicationPolicy
  def index?   = true
  def create?  = !viewer?
  def destroy? = !viewer? && own_note?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.joins(:conversation).merge(Conversation.for_owner(user.organization))
    end
  end

  private

  def viewer?
    user.viewer?
  end

  def own_note?
    record.user_id == user.id || user.admin?
  end
end

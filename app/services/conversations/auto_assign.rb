module Conversations
  # Applied to a brand-new inbound conversation with no assignee. An active
  # routing rule with action {type: "assign_team", team_id:} puts it in a team;
  # the team's strategy (round_robin / load_balanced) then picks the user.
  class AutoAssign
    def self.call(conversation) = new(conversation).call

    def initialize(conversation)
      @conversation = conversation
    end

    def call
      return if @conversation.assigned_user_id.present?

      org  = @conversation.organization
      team = @conversation.team || team_from_rules(org)
      return unless team

      user = pick_user(team)
      @conversation.update!(team: team, assigned_user: user)
      team.update_columns(last_assigned_user_id: user.id) if user && team.assignment_strategy == "round_robin"
    end

    # Used by RoutingRule matching and by tests.
    def self.matches?(rule, conversation)
      Array(rule.conditions).all? do |cond|
        cond = cond.to_h.with_indifferent_access
        case cond[:field]
        when "any"                  then true
        when "channel"              then conversation.messaging_account.channel == cond[:value]
        when "messaging_account_id" then conversation.messaging_account_id == cond[:value]
        when "contact_phone_number" then conversation.contact_phone_number == cond[:value]
        else false
        end
      end
    end

    private

    def team_from_rules(org)
      org.routing_rules.active.ordered.each do |rule|
        action = (rule.action || {}).with_indifferent_access
        next unless action[:type] == "assign_team" && self.class.matches?(rule, @conversation)

        team = org.teams.find_by(id: action[:team_id])
        return team if team
      end
      nil
    end

    def pick_user(team)
      ids = team.team_memberships.order(:user_id).pluck(:user_id)
      return if ids.empty?

      case team.assignment_strategy
      when "round_robin"
        last = team.last_assigned_user_id
        ids.find { |id| last && id > last } || ids.first
      when "load_balanced"
        counts = Conversation.where(assigned_user_id: ids, status: %w[open pending]).group(:assigned_user_id).count
        ids.min_by { |id| counts[id].to_i }
      end&.then { |id| User.find(id) }
    end
  end
end

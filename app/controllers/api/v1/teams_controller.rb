module Api
  module V1
    class TeamsController < Api::V1::BaseController
      before_action :set_team, only: %i[show update destroy]

      def index
        teams = policy_scope(Team).includes(:users).order(:name)
        render_success(data: teams.map { |t| serialize(t) })
      end

      def show
        render_success(data: serialize(@team))
      end

      def create
        team = current_organization.teams.build(team_params.except(:member_ids))
        authorize team
        Team.transaction do
          team.save!
          sync_members(team)
        end
        render_success(data: serialize(team.reload), status: :created)
      end

      def update
        Team.transaction do
          @team.update!(team_params.except(:member_ids))
          sync_members(@team)
        end
        render_success(data: serialize(@team.reload))
      end

      def destroy
        @team.destroy!
        render_success(data: { id: @team.id })
      end

      private

      def set_team
        @team = policy_scope(Team).find(params[:id])
        authorize @team
      end

      def team_params
        params.require(:team).permit(:name, :assignment_strategy, member_ids: [])
      end

      def sync_members(team)
        return unless params[:team]&.key?(:member_ids)

        ids = Array(team_params[:member_ids]).compact_blank.uniq
        team.team_memberships.where.not(user_id: ids).destroy_all
        (ids - team.team_memberships.pluck(:user_id)).each do |uid|
          team.team_memberships.create!(user_id: uid)
        end
      end

      def serialize(team)
        {
          id: team.id,
          name: team.name,
          assignment_strategy: team.assignment_strategy,
          members: team.users.order(:first_name).map { |u| { id: u.id, name: u.full_name } }
        }
      end
    end
  end
end

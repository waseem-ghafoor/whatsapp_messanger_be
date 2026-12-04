module Api
  module V1
    class SlaPoliciesController < Api::V1::BaseController
      before_action :set_policy, only: %i[show update destroy]

      def index
        policies = policy_scope(SlaPolicy).for_org(current_organization).order(:name)
        render_success(data: policies.map { |p| serialize(p) })
      end

      def show
        render_success(data: serialize(@sla_policy))
      end

      def create
        sla = current_organization.sla_policies.build(sla_params)
        authorize sla
        sla.save!
        render_success(data: serialize(sla), status: :created)
      end

      def update
        @sla_policy.update!(sla_params)
        render_success(data: serialize(@sla_policy))
      end

      def destroy
        @sla_policy.destroy!
        render_success(data: { id: @sla_policy.id })
      end

      private

      def set_policy
        @sla_policy = policy_scope(SlaPolicy).find(params[:id])
        authorize @sla_policy
      end

      def sla_params
        params.require(:sla_policy).permit(:name, :first_response_minutes, :resolution_minutes, :active)
      end

      def serialize(sla)
        {
          id:                      sla.id,
          name:                    sla.name,
          first_response_minutes:  sla.first_response_minutes,
          resolution_minutes:      sla.resolution_minutes,
          active:                  sla.active
        }
      end
    end
  end
end

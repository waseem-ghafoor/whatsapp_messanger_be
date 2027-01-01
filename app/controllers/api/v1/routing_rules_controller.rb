module Api
  module V1
    class RoutingRulesController < Api::V1::BaseController
      before_action :set_rule, only: %i[show update destroy]

      def index
        rules = policy_scope(RoutingRule).for_org(current_organization).ordered
        render_success(data: rules.map { |r| serialize(r) })
      end

      def show
        render_success(data: serialize(@rule))
      end

      def create
        rule = current_organization.routing_rules.build(rule_params)
        authorize rule
        rule.save!
        render_success(data: serialize(rule), status: :created)
      end

      def update
        @rule.update!(rule_params)
        render_success(data: serialize(@rule))
      end

      def destroy
        @rule.destroy!
        render_success(data: { id: @rule.id })
      end

      private

      def set_rule
        @rule = policy_scope(RoutingRule).find(params[:id])
        authorize @rule
      end

      def rule_params
        params.require(:routing_rule).permit(:name, :priority, :active, conditions: %i[field value], action: {})
      end

      def serialize(rule)
        {
          id:         rule.id,
          name:       rule.name,
          conditions: rule.conditions,
          action:     rule.action,
          priority:   rule.priority,
          active:     rule.active
        }
      end
    end
  end
end

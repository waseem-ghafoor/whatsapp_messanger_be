module Api
  module V1
    class LabelsController < Api::V1::BaseController
      before_action :set_label, only: %i[show update destroy]

      def index
        labels = policy_scope(Label).for_org(current_organization).order(:name)
        render_success(data: labels.map { |l| serialize(l) })
      end

      def show
        render_success(data: serialize(@label))
      end

      def create
        label = current_organization.labels.build(label_params)
        authorize label
        label.save!
        render_success(data: serialize(label), status: :created)
      end

      def update
        @label.update!(label_params)
        render_success(data: serialize(@label))
      end

      def destroy
        @label.destroy!
        render_success(data: { id: @label.id })
      end

      private

      def set_label
        @label = policy_scope(Label).find(params[:id])
        authorize @label
      end

      def label_params
        params.require(:label).permit(:name, :color, :description)
      end

      def serialize(label)
        {
          id:          label.id,
          name:        label.name,
          color:       label.color,
          description: label.description
        }
      end
    end
  end
end

module Api
  module V1
    class CannedResponsesController < Api::V1::BaseController
      before_action :set_canned_response, only: %i[show update destroy]

      def index
        responses = policy_scope(CannedResponse).for_org(current_organization)
        responses = responses.search_by_shortcut(params[:q]) if params[:q].present?
        responses = responses.order(:shortcut)
        render_success(data: responses.map { |r| serialize(r) })
      end

      def show
        render_success(data: serialize(@canned_response))
      end

      def create
        cr = current_organization.canned_responses.build(cr_params)
        authorize cr
        cr.save!
        render_success(data: serialize(cr), status: :created)
      end

      def update
        @canned_response.update!(cr_params)
        render_success(data: serialize(@canned_response))
      end

      def destroy
        @canned_response.destroy!
        render_success(data: { id: @canned_response.id })
      end

      private

      def set_canned_response
        @canned_response = policy_scope(CannedResponse).find(params[:id])
        authorize @canned_response
      end

      def cr_params
        params.require(:canned_response).permit(:shortcut, :name, :body)
      end

      def serialize(cr)
        { id: cr.id, shortcut: cr.shortcut, name: cr.name, body: cr.body }
      end
    end
  end
end

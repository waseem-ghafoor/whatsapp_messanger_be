require "test_helper"

class Api::V1::MessageTemplatesTest < ActionDispatch::IntegrationTest
  COMPONENTS = [
    { "type" => "HEADER", "format" => "TEXT", "text" => "Offer" },
    { "type" => "BODY", "text" => "Hi {{1}}, welcome!", "example" => { "body_text" => [ [ "Ali" ] ] } },
    { "type" => "BUTTONS", "buttons" => [ { "type" => "URL", "text" => "Open", "url" => "https://example.com" } ] }
  ].freeze

  setup do
    ENV["META_GRAPH_API_VERSION"] ||= "v19.0"
    @account = messaging_accounts(:owner_account)
    @draft   = message_templates(:draft_template)
  end

  test "a saved draft keeps its content" do
    send_json :post, "/api/v1/message_templates.json", draft_params("promo")
    assert_response :created

    get "/api/v1/message_templates/#{json_body['data']['id']}.json", headers: auth_headers_for(users(:owner))
    assert_equal COMPONENTS, json_body["data"]["components"]
  end

  test "editing a draft saves its content, and leaves it alone when not sent" do
    send_json :patch, "/api/v1/message_templates/#{@draft.id}.json", { message_template: { components: COMPONENTS } }
    assert_response :ok
    assert_equal COMPONENTS, @draft.reload.components

    send_json :patch, "/api/v1/message_templates/#{@draft.id}.json", { message_template: { category: "utility" } }
    assert_response :ok
    assert_equal COMPONENTS, @draft.reload.components
  end

  test "submitting sends the content to Meta" do
    create = stub_request(:post, %r{graph.facebook.com/.+/message_templates})
      .with { |req| JSON.parse(req.body)["components"] == @draft.components }
      .to_return(status: 200, body: { id: "META1", status: "PENDING", category: "MARKETING" }.to_json,
                 headers: { "Content-Type" => "application/json" })

    send_json :post, "/api/v1/message_templates/#{@draft.id}/submit.json", {}

    assert_response :ok
    assert_requested create
    assert_equal "pending", @draft.reload.status
  end

  test "a template that can't be submitted explains why" do
    @draft.update!(components: [])
    send_json :post, "/api/v1/message_templates/#{@draft.id}/submit.json", {}
    assert_response :unprocessable_entity
    assert_equal "A BODY component is required", json_body["message"]
  end

  test "Meta's refusal is shown, not a server error" do
    stub_request(:post, %r{graph.facebook.com/.+/message_templates})
      .to_return(status: 400, body: { error: { code: 100, message: "Invalid parameter" } }.to_json,
                 headers: { "Content-Type" => "application/json" })
    send_json :post, "/api/v1/message_templates/#{@draft.id}/submit.json", {}
    assert_response :unprocessable_entity
    assert_match "Invalid parameter", json_body["message"]
  end

  test "a name already in use is explained" do
    send_json :post, "/api/v1/message_templates.json", draft_params(@draft.name)
    assert_response :unprocessable_entity
    assert_match "already has a template", json_body["message"]
  end

  private

  def draft_params(name)
    { message_template: { name: name, language: "en", category: "marketing", messaging_account_id: @account.id,
                          parameter_format: "positional", components: COMPONENTS } }
  end

  def send_json(verb, path, body)
    public_send(verb, path, params: body.to_json,
                            headers: auth_headers_for(users(:owner)).merge("Content-Type" => "application/json"))
  end
end

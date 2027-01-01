require "test_helper"

class Templates::ValidateTest < ActiveSupport::TestCase
  VALID_COMPONENTS = [
    {
      "type" => "BODY",
      "text" => "Hello {{1}}, your order is ready!",
      "example" => { "body_text" => [["Alice"]] }
    }
  ].freeze

  test "valid components return no errors" do
    errors = Templates::Validate.call(VALID_COMPONENTS, category: "marketing", parameter_format: "positional")
    assert_empty errors
  end

  test "missing body returns error" do
    errors = Templates::Validate.call([], category: "marketing", parameter_format: "positional")
    assert_any errors, "BODY component is required"
  end

  test "body over 1024 chars is invalid" do
    components = [{ "type" => "BODY", "text" => "x" * 1025 }]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "1024"
  end

  test "footer with variable is invalid" do
    components = VALID_COMPONENTS + [{ "type" => "FOOTER", "text" => "Hi {{1}}" }]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "Footer"
  end

  test "header TEXT over 60 chars is invalid" do
    components = [
      { "type" => "HEADER", "format" => "TEXT", "text" => "x" * 61 },
      VALID_COMPONENTS[0]
    ]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "60"
  end

  test "header with more than 1 variable is invalid" do
    components = [
      { "type" => "HEADER", "format" => "TEXT", "text" => "Hi {{1}} and {{2}}" },
      VALID_COMPONENTS[0]
    ]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "at most 1 variable"
  end

  test "body with no examples for variables returns error" do
    components = [{ "type" => "BODY", "text" => "Hello {{1}}!" }]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "example"
  end

  test "URL button with dynamic var not at end is invalid" do
    components = VALID_COMPONENTS + [{
      "type" => "BUTTONS",
      "buttons" => [{ "type" => "URL", "text" => "Go", "url" => "https://{{1}}.example.com" }]
    }]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "end"
  end

  test "more than 2 URL buttons is invalid" do
    buttons = 3.times.map { |i| { "type" => "URL", "text" => "Link #{i}", "url" => "https://example.com" } }
    components = VALID_COMPONENTS + [{ "type" => "BUTTONS", "buttons" => buttons }]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "URL"
  end

  test "body starting with variable is invalid" do
    components = [{ "type" => "BODY", "text" => "{{1}} hello", "example" => { "body_text" => [["val"]] } }]
    errors = Templates::Validate.call(components, category: "marketing")
    assert_any errors, "start"
  end

  private

  def assert_any(errors, text)
    assert errors.any? { |e| e.include?(text) }, "Expected an error containing '#{text}', got: #{errors.inspect}"
  end
end

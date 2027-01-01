require "test_helper"

class MessageTemplateTest < ActiveSupport::TestCase
  setup do
    @account  = messaging_accounts(:owner_account)
    @org      = organizations(:owner_org)
  end

  test "valid template with minimal fields" do
    tmpl = MessageTemplate.new(
      messaging_account: @account,
      organization:      @org,
      name:              "my_template",
      language:          "en",
      category:          "marketing",
      status:            "draft",
      components:        []
    )
    assert tmpl.valid?, tmpl.errors.full_messages.inspect
  end

  test "name must be lowercase with underscores only" do
    tmpl = MessageTemplate.new(
      messaging_account: @account,
      organization:      @org,
      name:              "Invalid Name!",
      language:          "en",
      components:        []
    )
    refute tmpl.valid?
    assert_includes tmpl.errors[:name].first, "lowercase"
  end

  test "status restricted to known values" do
    tmpl = MessageTemplate.new(
      messaging_account: @account,
      organization:      @org,
      name:              "test",
      language:          "en",
      status:            "bogus",
      components:        []
    )
    refute tmpl.valid?
    assert_includes tmpl.errors[:status].first, "is not included"
  end

  test "draft? approved? rejected? helpers" do
    tmpl = message_templates(:draft_template)
    assert tmpl.draft?
    refute tmpl.approved?

    tmpl2 = message_templates(:approved_template)
    assert tmpl2.approved?
  end

  test "editable_at_meta? false within 24h of last edit" do
    tmpl = message_templates(:approved_template)
    tmpl.update_column(:last_edited_at, 1.hour.ago)
    refute tmpl.editable_at_meta?
  end

  test "editable_at_meta? true after 24h" do
    tmpl = message_templates(:approved_template)
    tmpl.update_column(:last_edited_at, 25.hours.ago)
    assert tmpl.editable_at_meta?
  end

  test "edit_limit_reached? when 10 edits in 30 days" do
    tmpl = message_templates(:approved_template)
    tmpl.update_column(:edit_count_30d, 10)
    assert tmpl.edit_limit_reached?
  end
end

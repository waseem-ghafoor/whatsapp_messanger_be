require "test_helper"

class MessageMediumTest < ActiveSupport::TestCase
  setup do
    @message = messages(:owner_message)
  end

  test "belongs to message" do
    medium = MessageMedium.new(message: @message)
    assert medium.valid?
  end

  test "invalid without message" do
    medium = MessageMedium.new
    assert_not medium.valid?
    assert_includes medium.errors[:message], "must exist"
  end

  test "ALLOWED_MIME_TYPES includes expected types" do
    assert_includes MessageMedium::ALLOWED_MIME_TYPES, "image/jpeg"
    assert_includes MessageMedium::ALLOWED_MIME_TYPES, "image/png"
    assert_includes MessageMedium::ALLOWED_MIME_TYPES, "video/mp4"
    assert_includes MessageMedium::ALLOWED_MIME_TYPES, "audio/ogg"
    assert_includes MessageMedium::ALLOWED_MIME_TYPES, "application/pdf"
  end

  test "MAX_FILE_SIZE is 16MB" do
    assert_equal 16.megabytes, MessageMedium::MAX_FILE_SIZE
  end
end

require "test_helper"

class Messaging::AudioTranscoderTest < ActiveSupport::TestCase
  setup do
    skip "ffmpeg not installed" unless Messaging::AudioTranscoder.available?
    # What Chrome records: Opus audio inside an mp4 container.
    @input = Tempfile.new([ "chrome-voice", ".m4a" ], binmode: true)
    system(Messaging::AudioTranscoder.ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
           "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
           "-c:a", "libopus", "-f", "mp4", @input.path, exception: true)
  end

  teardown { @input&.close! }

  test "WhatsApp gets ogg/opus" do
    out = Messaging::AudioTranscoder.call(file: @input, provider: "meta_whatsapp", filename: "voice-1.m4a")
    data = out.io.read
    assert_equal "audio/ogg", out.content_type
    assert_equal "voice-1.ogg", out.filename
    assert data.start_with?("OggS")
    assert_includes data, "OpusHead"
  ensure
    out&.io&.close!
  end

  test "Messenger gets m4a/AAC, not Opus" do
    out = Messaging::AudioTranscoder.call(file: @input, provider: "meta_messenger", filename: "voice-1.m4a")
    data = out.io.read
    assert_equal "audio/mp4", out.content_type
    assert_equal "voice-1.m4a", out.filename
    assert_includes data, "mp4a"
    assert_not_includes data, "Opus"
  ensure
    out&.io&.close!
  end

  test "raises a clear error for a file that isn't audio" do
    bad = Tempfile.new("bad", binmode: true)
    bad.write("not audio"); bad.flush
    error = assert_raises(Messaging::AudioTranscoder::Error) do
      Messaging::AudioTranscoder.call(file: bad, provider: "meta_whatsapp")
    end
    assert_match(/Audio conversion failed/, error.message)
  ensure
    bad&.close!
  end
end

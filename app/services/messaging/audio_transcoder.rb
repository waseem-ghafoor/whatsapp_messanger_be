require "open3"
require "tempfile"

module Messaging
  # Converts an uploaded audio file into a format the recipient's app can play.
  #
  # Browsers record voice notes in whatever they support (Chrome: Opus inside
  # an mp4 container), which the Messenger and WhatsApp apps will accept but
  # not play. Each channel gets the format its app plays natively:
  #   - WhatsApp, 360dialog, Telegram: ogg/opus mono (shown as a voice note)
  #   - Messenger, Instagram:          m4a/AAC
  class AudioTranscoder
    class Error < StandardError; end

    Output = Struct.new(:io, :filename, :content_type, keyword_init: true)

    OGG_OPUS = { ext: "ogg", content_type: "audio/ogg",
                 args: %w[-c:a libopus -b:a 32k -application voip] }.freeze
    M4A_AAC  = { ext: "m4a", content_type: "audio/mp4",
                 args: %w[-c:a aac -b:a 64k -movflags +faststart -f mp4] }.freeze

    TARGETS = {
      "meta_whatsapp"      => OGG_OPUS,
      "three_sixty_dialog" => OGG_OPUS,
      "telegram"           => OGG_OPUS,
      "meta_messenger"     => M4A_AAC,
      "meta_instagram"     => M4A_AAC
    }.freeze

    TIMEOUT = 60

    def self.ffmpeg
      ENV.fetch("FFMPEG_PATH", "ffmpeg")
    end

    def self.available?
      _out, status = Open3.capture2e(ffmpeg, "-version")
      status.success?
    rescue SystemCallError
      false
    end

    # file: an uploaded file (responds to #path or #tempfile) or an IO.
    # Returns an Output whose io is an open Tempfile; the caller closes it.
    def self.call(file:, provider:, filename: nil)
      new(file: file, provider: provider, filename: filename).call
    end

    def initialize(file:, provider:, filename:)
      @file     = file
      @target   = TARGETS.fetch(provider.to_s, M4A_AAC)
      @basename = File.basename(filename.presence || "voice", ".*")
    end

    def call
      out = Tempfile.new([ "voice", ".#{@target[:ext]}" ], binmode: true)
      cmd = [ self.class.ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
              "-i", input_path, "-vn", "-ac", "1", *@target[:args], out.path ]

      log, status = run(cmd)
      unless status&.success? && File.size?(out.path)
        out.close!
        raise Error, "Audio conversion failed: #{log.to_s.lines.last(3).join.strip.presence || 'ffmpeg error'}"
      end

      out.rewind
      Output.new(io: out, filename: "#{@basename}.#{@target[:ext]}", content_type: @target[:content_type])
    rescue SystemCallError => e
      out&.close!
      raise Error, "Audio conversion unavailable (ffmpeg not installed?): #{e.message}"
    ensure
      @input_tmp&.close!
    end

    private

    def input_path
      return @file.path if @file.respond_to?(:path) && @file.path
      return @file.tempfile.path if @file.respond_to?(:tempfile)

      @input_tmp = Tempfile.new("voice-in", binmode: true)
      IO.copy_stream(@file, @input_tmp)
      @input_tmp.flush
      @input_tmp.path
    end

    def run(cmd)
      Open3.popen2e(*cmd) do |stdin, out_err, wait|
        stdin.close
        reader = Thread.new { out_err.read }
        unless wait.join(TIMEOUT)
          Process.kill("KILL", wait.pid) rescue nil
          raise Error, "Audio conversion timed out"
        end
        [ reader.value, wait.value ]
      end
    end
  end
end

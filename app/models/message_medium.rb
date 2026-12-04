class MessageMedium < ApplicationRecord
  self.table_name = "message_media"

  belongs_to :message
  has_one_attached :file

  ALLOWED_MIME_TYPES = %w[
    image/jpeg image/png image/webp
    video/mp4
    audio/ogg audio/mpeg audio/mp4 audio/aac
    application/pdf
    application/msword
    application/vnd.openxmlformats-officedocument.wordprocessingml.document
  ].freeze

  MAX_FILE_SIZE = 16.megabytes

  validates :message, presence: true
end

module Users
  class Serializer
    def self.call(user)
      {
        id: user.id,
        first_name: user.first_name,
        last_name: user.last_name,
        name: user.full_name,
        email: user.email,
        phone: user.phone,
        avatar_url: user.avatar_url,
        confirmed: user.confirmed?,
        created_at: user.created_at.iso8601
      }
    end
  end
end

module Api
  module V1
    # A user managing their own profile — every action operates on
    # current_user directly, so unlike most controllers here there's no
    # Pundit policy (nothing to scope: "is this your own account" is
    # already guaranteed by not taking an :id param at all).
    class UsersController < BaseController
      MAX_AVATAR_SIZE = 5.megabytes

      def show
        render json: { data: serialize(current_user) }, status: :ok
      end

      # PATCH /users/me — first_name/last_name/phone need no confirmation;
      # changing email does, since it's part of how this account signs in.
      # A changed email also changes uid (see User#sync_uid_with_email) —
      # devise_token_auth looks up the signed-in user by the uid *embedded
      # in the client's current token*, so the token the browser is holding
      # would otherwise be orphaned the instant this succeeds. Reissuing it
      # here keeps the caller signed in through the change instead of silently logging them out.
      def update
        if changing_email? && !current_user.valid_password?(params[:current_password].to_s)
          return render_error(message: "Current password is incorrect.", status: :unprocessable_entity)
        end

        was_changing_email = changing_email?

        if current_user.update(update_params)
          response.headers.merge!(current_user.create_new_auth_token) if was_changing_email
          render json: { data: serialize(current_user) }, status: :ok
        else
          render json: { success: false, message: "Validation failed.", errors: current_user.errors.to_hash }, status: :unprocessable_entity
        end
      end

      # PATCH /users/me/password — Devise's own update_with_password both
      # verifies current_password and refuses the update if it's wrong, so
      # there's no separate check needed before calling it here. Reissues
      # the token same as #update — devise_token_auth can drop other
      # sessions' tokens on a password change, and may drop this very
      # request's own token along with them.
      def update_password
        if current_user.update_with_password(password_params)
          response.headers.merge!(current_user.create_new_auth_token)
          render json: { data: serialize(current_user) }, status: :ok
        else
          render json: { success: false, message: "Validation failed.", errors: current_user.errors.to_hash }, status: :unprocessable_entity
        end
      end

      # POST /users/me/avatar — multipart: avatar.
      def update_avatar
        file = params[:avatar]
        return render_error(message: "No file uploaded.", status: :bad_request) unless file
        return render_error(message: "File exceeds the 5 MB limit.", status: :unprocessable_entity) if file.size > MAX_AVATAR_SIZE

        current_user.avatar.attach(file)
        render json: { data: serialize(current_user) }, status: :ok
      end

      def destroy_avatar
        current_user.avatar.purge
        render json: { data: serialize(current_user) }, status: :ok
      end

      private

      def changing_email?
        update_params[:email].present? && update_params[:email] != current_user.email
      end

      def update_params
        params.require(:user).permit(:first_name, :last_name, :phone, :email)
      end

      def password_params
        params.require(:user).permit(:current_password, :password, :password_confirmation)
      end

      def serialize(user)
        Users::Serializer.call(user)
      end
    end
  end
end

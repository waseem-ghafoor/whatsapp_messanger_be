Rails.application.routes.draw do
  # API documentation — served by rswag-api (raw spec) and rswag-ui (browser).
  # The spec lives in swagger/v1/openapi.yaml and is hand-maintained.
  mount Rswag::Ui::Engine  => "/api-docs"
  mount Rswag::Api::Engine => "/api-docs"

  # Meta webhook — outside both API namespaces (spec §42); no user auth
  scope module: :webhooks, path: "api/webhooks" do
    namespace :meta do
      get  "whatsapp",   to: "whatsapp#verify"
      post "whatsapp",   to: "whatsapp#create"
      get  "messenger",  to: "messenger#verify"
      post "messenger",  to: "messenger#create"
      get  "instagram",  to: "instagram#verify"
      post "instagram",  to: "instagram#create"
    end

    namespace :three_sixty_dialog do
      post "whatsapp", to: "whatsapp#create"
    end

    namespace :telegram do
      post "bot", to: "bot#create"
    end
  end

  namespace :api do
    namespace :v1 do
      # Confirmation and password reset go through EmailConfirmationsController
      # and PasswordResetsController (the frontend's /confirm-email and
      # /reset-password pages post the token) instead of devise_token_auth's
      # redirecting GETs.
      mount_devise_token_auth_for "User", at: "users", skip: %i[confirmations passwords omniauth_callbacks],
                                          controllers: { registrations: "api/v1/registrations", sessions: "api/v1/sessions" }
      post "users/confirmation", to: "email_confirmations#create"
      post "users/confirmation/resend", to: "email_confirmations#resend"
      post "users/confirmation/change_email", to: "email_confirmations#change_email"
      post "users/password/forgot", to: "password_resets#create"
      post "users/password/reset", to: "password_resets#update"
      get "auth/google", to: "auth/google#show"
      post "auth/google", to: "auth/google#create"
      get "stats", to: "stats#show"

      # Live updates: token for the WebSocket at /api/cable, and the bell
      post "cable_token", to: "cable_tokens#create"
      resources :notifications, only: %i[index] do
        patch :read, on: :member
        post  :read_all, on: :collection
      end

      get "users/me", to: "users#show"
      patch "users/me", to: "users#update"
      patch "users/me/password", to: "users#update_password"
      post "users/me/avatar", to: "users#update_avatar"
      delete "users/me/avatar", to: "users#destroy_avatar"

      resources :telegram_accounts, only: %i[index show create update destroy] do
        member do
          delete :remove
          post :test_connection
          post :setup_webhook
        end
      end

      resources :whatsapp_accounts, only: %i[index show create update destroy] do
        member do
          delete :remove
          post :test_connection
        end
        resources :messages, only: %i[create],
                             controller: "whatsapp_accounts/messages"
        collection do
          get  "embedded_signup/config", to: "whatsapp_accounts/embedded_signup#signup_config"
          post "embedded_signup",        to: "whatsapp_accounts/embedded_signup#create"
          post "embedded_signup/numbers", to: "whatsapp_accounts/embedded_signup#numbers"
          post "embedded_signup/phone_numbers", to: "whatsapp_accounts/embedded_signup#add_number"
          post "embedded_signup/phone_numbers/:phone_number_id/request_code", to: "whatsapp_accounts/embedded_signup#request_code"
          post "embedded_signup/phone_numbers/:phone_number_id/verify", to: "whatsapp_accounts/embedded_signup#verify_number"
        end
      end

      resources :messenger_accounts, only: %i[index show create update destroy] do
        member do
          delete :remove
          post :test_connection
        end
      end

      resources :instagram_accounts, only: %i[index show create update destroy] do
        member do
          delete :remove
          post :test_connection
        end
      end

      # One-click Facebook Login connect (Messenger + Instagram)
      get  "meta_connect/settings", to: "meta_connect#settings"
      post "meta_connect/sessions", to: "meta_connect#create_session"
      post "meta_connect/pages",    to: "meta_connect#connect_pages"

      # WA-005: internal management
      resources :api_applications, only: %i[index show create update destroy] do
        resources :tokens, only: %i[create destroy], controller: "api_applications/tokens"
      end
      resources :api_webhooks, only: %i[show] do
        member do
          get :deliveries
        end
      end

      resources :conversations, only: %i[index show update] do
        member do
          patch :assign
          post  :refresh_profile
          post  :label,   path: "labels/:label_id"
          delete :unlabel, path: "labels/:label_id"
        end
        collection do
          patch :bulk_update
        end
        resources :messages,          only: %i[create],  controller: "conversations/messages" do
          post :resend, on: :member
        end
        resources :internal_notes,    only: %i[index create destroy], controller: "conversations/internal_notes"
        resources :scheduled_messages, only: %i[index create destroy]
      end

      resources :contacts,          only: %i[index show create update destroy]
      resources :labels,            only: %i[index show create update destroy]
      resources :teams,             only: %i[index show create update destroy]
      resources :canned_responses,  only: %i[index show create update destroy]
      resources :routing_rules,     only: %i[index show create update destroy]
      resources :sla_policies,      only: %i[index show create update destroy]
      resources :message_templates, only: %i[index show create update destroy] do
        collection do
          post :sync
          post :media         # upload header media → returns handle
        end
        member do
          post :submit        # draft/rejected → pending (Meta call)
          post :duplicate
          post :preview       # render with variable values
        end
      end
      resources :broadcasts,        only: %i[index show create update destroy] do
        collection do
          post :audience_preview  # count opted-in contacts for an audience
        end
        member do
          post :launch
          post :pause
          post :resume
          post :cancel
          post :preview           # render the template for one recipient
        end
      end

      resources :webhooks, only: %i[index show create update destroy] do
        member do
          post :test
          get  :delivery_logs
        end
        resources :deliveries, only: [], param: :delivery_id, controller: "webhooks" do
          member do
            post :resend_delivery, path: "resend"
          end
        end
      end

      # WA-011: Organization tenancy
      resource :organization, only: %i[show update] do
        post   "invitations",          to: "organizations/invitations#create"
        get    "members",              to: "organizations/members#index"
        get    "members/:user_id",     to: "organizations/members#show",   as: :organization_member
        patch  "members/:user_id",     to: "organizations/members#update"
        delete "members/:user_id",     to: "organizations/members#destroy"
      end
    end
  end

  namespace :open_api do
    namespace :v1 do
      get "ping", to: "pings#show"

      # Account connections — all types manageable via API token, no login required
      resources :whatsapp_accounts, only: %i[index show create update destroy] do
        member do
          post :test_connection
        end
      end

      resources :telegram_accounts, only: %i[index show create update destroy] do
        member do
          post :test_connection
          post :setup_webhook
        end
      end

      resources :messenger_accounts, only: %i[index show create update destroy] do
        member do
          post :test_connection
        end
      end

      resources :instagram_accounts, only: %i[index show create update destroy] do
        member do
          post :test_connection
        end
      end

      resources :messages,          only: %i[create show]
      resources :message_templates, only: %i[index show]
      resources :conversations,     only: %i[index show] do
        resources :messages, only: %i[index], controller: "conversations/messages"
      end
      resources :webhooks, only: %i[index show create update destroy] do
        member do
          post :test
          get  :deliveries
        end
        resources :deliveries, only: [], param: :delivery_id, controller: "webhooks" do
          member do
            post :resend
          end
        end
      end
    end
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check
end

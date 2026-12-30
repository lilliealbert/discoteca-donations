class Volunteers::PasswordsController < Devise::PasswordsController
  include RateLimited

  limit_requests to: 10, within: 1.hour, back_to: :new_volunteer_session_path, only: :create
end

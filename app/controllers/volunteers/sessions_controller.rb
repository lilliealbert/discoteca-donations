class Volunteers::SessionsController < Devise::SessionsController
  include RateLimited

  # Volunteers often share the school's IP address, so keep these generous.
  limit_requests to: 20, within: 3.minutes, back_to: :new_volunteer_session_path, only: :create
end

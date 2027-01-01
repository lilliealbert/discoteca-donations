Rails.application.routes.draw do
  devise_for :volunteers, controllers: {
    registrations: "volunteers/registrations",
    sessions: "volunteers/sessions",
    passwords: "volunteers/passwords"
  }
  resources :events, only: [:index, :show, :new, :create, :edit, :update] do
    patch :make_current, on: :member
    resources :donations, only: [:index]
    get "auction_listings/export", to: "auction_listings#export", as: :export_auction_listings
    get "export_donation_requests", to: "events#export_donation_requests", as: :export_donation_requests
    get "export_donations", to: "events#export_donations", as: :export_donations
  end
  resources :donors, only: [:index, :show, :edit, :update]
  resources :volunteers, only: [:index, :show] do
    member do
      patch :revoke_access
      patch :restore_access
    end
  end
  resources :donation_requests, only: [:show, :new, :create, :edit, :update] do
    resources :sent_emails, only: [:update, :destroy], param: :number, constraints: { number: /[1-4]/ }
    patch :still_talking, on: :member
    collection do
      get :offered
    end
  end
  resources :donations, only: [:show, :edit, :update] do
    resource :auction_listing, only: [:new, :create, :edit, :update, :destroy]
    resource :auction_listing_generation, only: [:create]
  end
  resource :digest_opt_out, only: [:show, :create]
  resources :bulk_imports, only: [:new, :create]
  resources :templates, only: [:index, :edit, :update, :destroy]

  get "offer", to: "public_offers#new", as: :new_public_offer
  post "offer", to: "public_offers#create", as: :public_offers
  get "offer/thank_you", to: "public_offers#thank_you", as: :thank_you_public_offers

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  root "volunteers#dashboard"
end

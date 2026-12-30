# Counters live in process memory rather than Rails.cache so that login and the
# public form don't depend on the Solid Cache tables existing. Each Puma process
# therefore counts separately; use a shared store if we ever run more than one.
module RateLimited
  extend ActiveSupport::Concern

  STORE = ActiveSupport::Cache::MemoryStore.new(size: 8.megabytes)

  class_methods do
    def limit_requests(to:, within:, back_to:, **options)
      rate_limit to: to, within: within, store: STORE,
                 with: -> { redirect_to public_send(back_to), alert: "Too many attempts. Please wait a while and try again." },
                 **options
    end
  end
end

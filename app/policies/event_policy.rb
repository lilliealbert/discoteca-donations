# frozen_string_literal: true

class EventPolicy < ApplicationPolicy
  # Exports contain donor and volunteer contact details in bulk.
  def export?
    admin?
  end
end

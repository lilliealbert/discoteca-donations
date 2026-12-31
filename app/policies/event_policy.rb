# frozen_string_literal: true

class EventPolicy < ApplicationPolicy
  def make_current?
    admin?
  end

  # Exports contain donor and volunteer contact details in bulk.
  def export?
    admin?
  end
end

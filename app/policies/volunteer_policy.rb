# frozen_string_literal: true

class VolunteerPolicy < ApplicationPolicy
  def index?
    admin?
  end

  def show?
    admin? || record == volunteer
  end

  # Admins can't lock each other (or themselves) out.
  def revoke_access?
    admin? && !record.admin?
  end

  def restore_access?
    admin?
  end
end

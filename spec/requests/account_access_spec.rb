require "rails_helper"

RSpec.describe "Account access", type: :request do
  let(:password) { "password123" }
  let(:admin) { Volunteer.create!(email: "admin@example.com", password: password, name: "Admin", admin: true) }
  let(:volunteer) { Volunteer.create!(email: "vol@example.com", password: password, name: "Vol") }

  before { Event.create!(name: "DiscoTECA", year: 2026, current: true, date: Date.tomorrow) }

  def log_in(account, with: password)
    post volunteer_session_path, params: { volunteer: { email: account.email, password: with } }
  end

  it "signs in new volunteers straight away, ignoring attempts to become an admin" do
    post volunteer_registration_path, params: { volunteer: {
      name: "Newbie", email: "newbie@example.com", password: password, password_confirmation: password, admin: true
    } }
    expect(Volunteer.find_by!(email: "newbie@example.com")).not_to be_admin

    get donors_path
    expect(response).to have_http_status(:ok)
  end

  it "ends an existing session and blocks login when access is revoked" do
    log_in(volunteer)
    get donors_path
    expect(response).to have_http_status(:ok)

    volunteer.update!(access_revoked_at: Time.current)
    get donors_path
    expect(response).to redirect_to(new_volunteer_session_path)
    expect(flash[:alert]).to include("access has been turned off")

    log_in(volunteer)
    get donors_path
    expect(response).to redirect_to(new_volunteer_session_path)
  end

  it "does not let a password reset get around revoked access" do
    revoked = Volunteer.create!(email: "gone@example.com", password: password, name: "Gone", access_revoked_at: Time.current)
    token = revoked.send_reset_password_instructions
    put volunteer_password_path, params: { volunteer: {
      reset_password_token: token, password: "newpassword1", password_confirmation: "newpassword1"
    } }
    get donors_path
    expect(response).to redirect_to(new_volunteer_session_path)
  end

  it "lets admins revoke and restore access from the volunteer's page" do
    log_in(admin)
    get volunteer_path(volunteer)
    expect(response.body).to include("Revoke access")

    patch revoke_access_volunteer_path(volunteer)
    expect(volunteer.reload).to be_access_revoked
    expect(response).to redirect_to(volunteer_path(volunteer))
    follow_redirect!
    expect(response.body).to include("Restore access")

    patch restore_access_volunteer_path(volunteer)
    expect(volunteer.reload).not_to be_access_revoked
  end

  it "doesn't show volunteers the access button on their own page" do
    log_in(volunteer)
    get volunteer_path(volunteer)
    expect(response.body).not_to include("Revoke access")
  end

  it "can revoke an older account that has no name" do
    volunteer.update_columns(name: nil)
    log_in(admin)
    patch revoke_access_volunteer_path(volunteer)
    expect(volunteer.reload).to be_access_revoked
    patch restore_access_volunteer_path(volunteer)
    expect(volunteer.reload).not_to be_access_revoked
  end

  it "still shows the login page when the current auction doesn't exist" do
    Event.delete_all
    get new_volunteer_session_path
    expect(response).to have_http_status(:ok)
  end

  it "keeps volunteers away from access controls and other people's details" do
    other = Volunteer.create!(email: "other@example.com", password: password, name: "Other")
    log_in(volunteer)
    patch revoke_access_volunteer_path(other)
    expect(other.reload).not_to be_access_revoked
    get volunteers_path
    expect(response).to redirect_to(root_path)
    get volunteer_path(admin)
    expect(response).to redirect_to(root_path)
    get volunteer_path(volunteer)
    expect(response).to have_http_status(:ok)
  end

  it "never revokes an admin" do
    other = Volunteer.create!(email: "other@example.com", password: password, name: "Other", admin: true)
    log_in(admin)
    patch revoke_access_volunteer_path(other)
    expect(other.reload).not_to be_access_revoked
  end

  describe "account settings" do
    before { log_in(volunteer) }

    it "requires the current password to change the password" do
      put volunteer_registration_path, params: { volunteer: { email: volunteer.email, password: "changed12345", password_confirmation: "changed12345", current_password: "" } }
      expect(volunteer.reload.valid_password?(password)).to be(true)
    end

    it "won't delete an account that has auction records" do
      request = DonationRequest.create!(donor: Donor.create!(name: "D"), event: Event.first, volunteer: volunteer, request_status: :asked_once)
      delete volunteer_registration_path
      expect(response).to redirect_to(edit_volunteer_registration_path)
      expect(DonationRequest.exists?(request.id)).to be(true)
    end

    it "deletes an account with no auction records" do
      expect { delete volunteer_registration_path }.to change(Volunteer, :count).by(-1)
    end

    it "changes the name without the current password" do
      put volunteer_registration_path, params: { volunteer: { name: "Renamed", email: volunteer.email, password: "", password_confirmation: "", current_password: "" } }
      expect(volunteer.reload.name).to eq("Renamed")
    end

    it "requires the current password to change the email" do
      put volunteer_registration_path, params: { volunteer: { email: "taken-over@example.com", current_password: "" } }
      expect(volunteer.reload.email).to eq("vol@example.com")

      put volunteer_registration_path, params: { volunteer: { email: "moved@example.com", current_password: password } }
      expect(volunteer.reload.email).to eq("moved@example.com")
    end
  end

  it "gives the same reset response for known and unknown emails" do
    responses = [volunteer.email, "nobody@example.com"].map do |email|
      post volunteer_password_path, params: { volunteer: { email: email } }
      [response.status, response.location, flash[:notice]]
    end
    expect(responses.uniq.size).to eq(1)
  end

  it "limits password reset requests" do
    11.times { post volunteer_password_path, params: { volunteer: { email: "nobody@example.com" } } }
    expect(flash[:alert]).to include("Too many attempts")
  end

  it "limits login attempts" do
    20.times { log_in(volunteer, with: "wrong-password") }
    log_in(volunteer)
    expect(response).to redirect_to(new_volunteer_session_path)
    expect(flash[:alert]).to include("Too many attempts")
  end
end

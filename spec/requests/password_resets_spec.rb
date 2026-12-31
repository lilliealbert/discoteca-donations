require "rails_helper"

RSpec.describe "Password resets", type: :request do
  let!(:volunteer) { Volunteer.create!(email: "vera@example.com", password: "old-password-1", name: "Vera") }

  before do
    RateLimited::STORE.clear
    ActionMailer::Base.deliveries.clear
  end

  def request_reset(email = volunteer.email)
    post volunteer_password_path, params: { volunteer: { email: email } }
  end

  it "emails a link that lets the volunteer choose a new password" do
    request_reset
    mail = ActionMailer::Base.deliveries.sole
    expect(mail.to).to eq(["vera@example.com"])
    expect(mail.reply_to).to eq(["auction@tecapta.org"])
    expect(mail.subject).to eq("Reset password instructions")
    expect(mail.body.to_s).to include("Hi Vera,", "within about 6 hours")

    link = Nokogiri::HTML(mail.body.to_s).at("a")["href"]
    get link
    expect(response).to have_http_status(:ok)
    token = Rack::Utils.parse_query(URI(link).query)["reset_password_token"]
    put volunteer_password_path, params: { volunteer: { reset_password_token: token, password: "new-password-1", password_confirmation: "new-password-1" } }
    expect(volunteer.reload.valid_password?("new-password-1")).to be(true)
  end

  it "gives the same answer for an unknown email, without sending anything" do
    request_reset
    known = [response.status, response.location, flash[:notice]]
    ActionMailer::Base.deliveries.clear
    request_reset("nobody@example.com")
    expect([response.status, response.location, flash[:notice]]).to eq(known)
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "doesn't let a revoked volunteer back in" do
    volunteer.update!(access_revoked_at: Time.current)
    token = volunteer.send(:set_reset_password_token)
    put volunteer_password_path, params: { volunteer: { reset_password_token: token, password: "new-password-1", password_confirmation: "new-password-1" } }
    get donors_path
    expect(response).to redirect_to(new_volunteer_session_path)
  end

  it "says so when the email can't be sent" do
    allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(Net::SMTPAuthenticationError.new(nil, message: "bad login"))
    request_reset
    expect(response).to redirect_to(new_volunteer_password_path)
    follow_redirect!
    expect(response.body).to include("couldn&#39;t send the email").or include("couldn't send the email")
  end
end

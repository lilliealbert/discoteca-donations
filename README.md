# DiscotecaDonations

A Rails application for managing donation collection and auction listings for school fundraising events. Built for DiscoTECA, a bilingual school auction.

## Features

### Donation Management
- Track the full lifecycle of donation solicitations from initial ask to received
- Assign volunteers to donation requests and monitor their progress
- Record donation details including type (digital/physical), quantity, and restrictions
- Mark donations as "in hand" when received

### Volunteer Coordination
- Volunteer authentication with admin roles
- Track volunteer activity and assigned donation requests
- Dashboard showing request status (unasked, asked, confirmed, declined)

### AI-Powered Auction Listings
- Automatically generate bilingual (English/Spanish) auction descriptions using Claude AI
- Categorize items (experiences, camps, museums, sports, food, etc.)
- Manage listing status from draft through export
- Export auction-ready CSV files for event management systems

### Public Donation Portal
- Allow external donors to submit donation offers without an account
- Automatic donor record creation

### Data Import/Export
- Bulk import donation requests from CSV
- Export donations, donation requests, and auction listings to CSV

## Requirements

- Ruby 3.4.13
- PostgreSQL
- Node.js 24.x
- Anthropic API key (for AI listing generation)

## Development Setup

### 1. Clone the repository

```bash
git clone <repository-url>
cd discoteca-donations
```

### 2. Install dependencies

```bash
bundle install
npm install
```

### 3. Configure environment

Create a `.env` file or set environment variables:

```bash
# Required for AI listing generation
ANTHROPIC_API_KEY=your_api_key_here
```

### 4. Setup database

```bash
bin/rails db:create
bin/rails db:migrate
bin/rails db:seed  # if seed data exists
```

### 5. Build assets

```bash
npm run build
npm run build:css
```

### 6. Start the server

```bash
bin/dev
```

This starts the Rails server along with asset watchers for JavaScript and CSS.

## Deploying to Heroku

The master key and `secret_key_base` were rotated in December 2026; the old ones are in public git history and must not be reused. Before the first deploy after that:

1. `heroku config:set RAILS_MASTER_KEY="$(cat config/master.key)"`
2. If `SECRET_KEY_BASE` is set on Heroku, it overrides the credentials file. Replace it: `heroku config:set SECRET_KEY_BASE="$(bin/rails secret)"`
3. `heroku config:set ANTHROPIC_API_KEY=...` with a new key

Migrations run automatically in the release phase. Keep a single Puma process (`WEB_CONCURRENCY` unset), because rate limits are counted in memory.

### Password reset emails

These send through the Mailgun add-on (`heroku addons:create mailgun:starter`), from a subdomain so the PTA's own email isn't affected.

1. In the Mailgun dashboard (`heroku addons:open mailgun`), add the sending subdomain, and add the DNS records it shows wherever the domain's DNS is managed.
2. Once it's verified, create an SMTP credential for that subdomain in Mailgun and set it on Heroku as `MAILGUN_SMTP_LOGIN` and `MAILGUN_SMTP_PASSWORD`. The add-on may leave these blank.
3. `heroku config:set APP_HOST=your-app.herokuapp.com MAIL_FROM=donations@mail.your-domain.org`. `APP_HOST` is the site's address without `https://`.

### Weekly reminder emails

On Mondays, volunteers get an email if they have donors to follow up with, or donors they claimed a week ago and never emailed. It uses the same Mailgun setup as password resets, so get that working first.

1. `heroku addons:create scheduler:standard`, then `heroku addons:open scheduler`
2. Add a job that runs `bin/rails weekly_digest:send` **every day at 4:00 PM UTC** (8 or 9am in San Francisco). It only sends on Mondays, or on Tuesdays to anyone Monday's run missed.
3. To check it works, send yourself one right away: `heroku run "bin/rails 'weekly_digest:test[you@example.com]'"`. You need at least one donor who's due.

Reminders stop after the auction's date. Volunteers can turn them off from the email or their account page.

### Volunteer accounts

Anyone can sign up and start helping right away. Admins should look over the Volunteers page now and then, and open any account they don't recognize and click "Revoke access"; it takes effect immediately and can be undone. To make someone an admin: `heroku run rails runner 'Volunteer.find_by!(email: "...").update_columns(admin: true)'`

## Starting a New Auction Year

An admin does this in the app, with no code changes:

1. Archive donors who are gone, from each donor's edit page.
2. Go to Events, then "Start new auction". Enter the name and year, and untick any donors to skip.
   The date, venue and times are optional and can be added later with "Edit"; the email templates use them.

The new event becomes the current auction right away. To switch back, open an older event and click "Make current".

## Running Tests

```bash
bundle exec rspec
```

## Key Models

| Model | Purpose |
|-------|---------|
| **Volunteer** | Users who solicit donations and manage the system |
| **Donor** | Individuals or businesses providing donations |
| **Event** | Fundraising events (e.g., DiscoTECA 2026) |
| **DonationRequest** | Tracks solicitation status for each donor/event |
| **OutreachEmail** | Each email sent to a donor, recorded when the request's status changes |
| **Donation** | Actual donations received with details |
| **AuctionListing** | Auction item generated from a donation |

## Donation Request Workflow

```
unasked → asked_once → asked_twice → asked_thrice → asked_four_times → yes/no
                                                                         ↓
                                                                     Donation created
                                                                         ↓
                                                                 AuctionListing generated
```

## Tech Stack

- **Framework**: Rails 8.1
- **Database**: PostgreSQL
- **Frontend**: Hotwire (Turbo + Stimulus), TailwindCSS 4.0
- **JavaScript**: esbuild
- **Authentication**: Devise
- **Authorization**: Pundit
- **AI Integration**: Anthropic Claude API

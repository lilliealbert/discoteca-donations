module ApplicationHelper
  # Only links real web addresses; older records may hold anything, including
  # javascript: URLs submitted through the public form.
  def website_link(website, **options)
    url = Donor.normalize_value_for(:website, website)
    return website unless url&.match?(Donor::HTTP_URL)

    link_to website, url, target: "_blank", rel: "noopener noreferrer", **options
  end
end

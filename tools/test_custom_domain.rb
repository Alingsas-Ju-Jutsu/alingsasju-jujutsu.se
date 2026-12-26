require "minitest/autorun"
require "tmpdir"
require "yaml"
require "jekyll"
require "nokogiri"

class CustomDomainTest < Minitest::Test
  DOMAIN = "https://alingsasju-jutsu.se"

  def test_custom_domain_and_pages_preview_urls
    root = File.expand_path("..", __dir__)
    config = YAML.load_file(File.join(root, "_config.yml"), aliases: true)
    assert_equal "alingsasju-jutsu.se", File.read(File.join(root, "CNAME")).strip
    assert_equal DOMAIN, config.fetch("url")
    assert_equal "", config.fetch("baseurl")

    Dir.mktmpdir do |temporary|
      production = build_site(root, File.join(temporary, "production"), DOMAIN, "")
      assert_domain_urls(production, DOMAIN, "")
      assert_equal "alingsasju-jutsu.se", File.read(File.join(production, "CNAME")).strip

      preview_origin = "https://alingsas-ju-jutsu.github.io"
      preview_base = "/alingsasju-jujutsu.se"
      preview = build_site(root, File.join(temporary, "preview"), preview_origin, preview_base)
      assert_domain_urls(preview, preview_origin, preview_base)
    end
  end

  private

  def build_site(root, destination, url, baseurl)
    site = Jekyll::Site.new(Jekyll.configuration(
      "source" => root,
      "destination" => destination,
      "config" => File.join(root, "_config.yml"),
      "url" => url,
      "baseurl" => baseurl,
      "quiet" => true
    ))
    Dir.chdir(root) { site.process }
    destination
  end

  def assert_domain_urls(destination, origin, baseurl)
    homepage = Nokogiri::HTML(File.read(File.join(destination, "index.html")))
    expected_homepage = "#{origin}#{baseurl}/"
    assert_equal expected_homepage, homepage.at_css('link[rel="canonical"]')["href"]

    sitemap = Nokogiri::XML(File.read(File.join(destination, "sitemap.xml"))) { |config| config.strict }
    locations = sitemap.xpath("//*[local-name()='loc']").map(&:text)
    assert_includes locations, expected_homepage
    assert locations.all? { |location| location.start_with?("#{origin}#{baseurl}/") },
           "Expected all sitemap URLs to use #{origin}#{baseurl}"

    robots = File.read(File.join(destination, "robots.txt"))
    assert_includes robots, "Sitemap: #{origin}#{baseurl}/sitemap.xml"
  end
end
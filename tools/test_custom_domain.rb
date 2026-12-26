require "minitest/autorun"
require "tmpdir"
require "yaml"
require "open3"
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
      production = build_production_site(root, File.join(temporary, "production"))
      assert_domain_urls(production, DOMAIN, "")
      assert_static_resource_urls(production, "")
      assert_equal "alingsasju-jutsu.se", File.read(File.join(production, "CNAME")).strip

      preview_origin = "https://alingsas-ju-jutsu.github.io"
      preview_base = "/alingsasju-jujutsu.se"
      preview = build_site(root, File.join(temporary, "preview"), preview_origin, preview_base)
      assert_domain_urls(preview, preview_origin, preview_base)
      assert_static_resource_urls(preview, preview_base)
    end
  end

  private

  def build_production_site(root, destination)
    stdout, stderr, status = Open3.capture3(
      {
        "JEKYLL_ENV" => "production",
        "PAGES_ORIGIN" => "https://alingsas-ju-jutsu.github.io",
        "PAGES_BASE_PATH" => "/alingsasju-jujutsu.se"
      },
      "bundle", "exec", "jekyll", "build", "--config", "_config.yml", "--destination", destination,
      chdir: root
    )
    assert status.success?, "Jekyll production build failed:\n#{stdout}\n#{stderr}"
    destination
  end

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

  def assert_static_resource_urls(destination, baseurl)
    homepage = Nokogiri::HTML(File.read(File.join(destination, "index.html")))
    expected_resources = {
      'link[rel="stylesheet"]' => "/assets/css/main.css",
      "script[src]" => "/assets/js/accessibility.js",
      ".wordmark img" => "/assets/images/cropped-test3.png",
      'link[rel="apple-touch-icon"]' => "/assets/images/apple-touch-icon.png"
    }

    expected_resources.each do |selector, path|
      element = homepage.at_css(selector)
      assert element, "Expected #{selector} on the homepage"
      attribute = selector.start_with?("script") || selector == ".wordmark img" ? "src" : "href"
      url = element[attribute]
      assert_equal "#{baseurl}#{path}", url
      assert File.file?(File.join(destination, path.delete_prefix("/"))), "Expected built resource #{path}"
    end

    happenings_link = homepage.css("#main-navigation a").find { |link| link.text.strip == "Händelser" }
    assert happenings_link, "Expected Händelser in the main navigation"
    assert_equal "#{baseurl}/foreningen/aktuellt/", happenings_link["href"]

    homepage.css("[href], [src]").each do |element|
      %w[href src].each do |attribute|
        url = element[attribute]
        next unless url&.start_with?("/")

        assert url.start_with?("#{baseurl}/"), "Unexpected root-relative URL: #{url}"
      end
    end
  end
end
require "fileutils"
require "minitest/autorun"
require "tmpdir"
require "yaml"
require "jekyll"
require "nokogiri"

class HandelserIntegrationTest < Minitest::Test
  def test_handelser_index_posts_images_navigation_and_empty_state
    root = File.expand_path("..", __dir__)
    Dir.mktmpdir do |temporary|
      source = File.join(temporary, "source")
      FileUtils.mkdir_p(source)
      %w[_config.yml _layouts _includes _plugins _data].each do |path|
        FileUtils.cp_r(File.join(root, path), source)
      end
      FileUtils.mkdir_p(File.join(source, "_club_pages"))
      FileUtils.cp_r(File.join(root, "_club_pages/foreningen"), File.join(source, "_club_pages"))
      FileUtils.mkdir_p(File.join(source, "_handelser"))
      image_path = File.join(source, "assets/images/handelser-test.svg")
      FileUtils.mkdir_p(File.dirname(image_path))
      File.write(image_path, '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"></svg>')

      empty_destination = File.join(temporary, "empty-site")
      build(source, empty_destination)
      empty_index = Nokogiri::HTML(File.read(File.join(empty_destination, "foreningen/aktuellt/index.html")))
      assert_equal "Händelser", empty_index.at_css("h1").text
      assert_includes empty_index.text, "Det finns inga publicerade händelser just nu."
      assert_empty empty_index.css(".news-list")

      write_post(source, "2026-11-20-traff-i-dojon", "En dag i dojon", "2026-11-20", "En kort berättelse från träningen.", "Text utan bild.")
      write_post(source, "2026-12-01-ny-medlem", "Välkommen till klubben", "2026-12-01", "Vi välkomnar en ny medlem.", "Vi är glada att ha en ny medlem i klubben.",
                 [{ "image" => "/assets/images/handelser-test.svg", "alt" => "En ny medlem i dojon" }])
      destination = File.join(temporary, "populated-site")
      site = build(source, destination)

      index = Nokogiri::HTML(File.read(File.join(destination, "foreningen/aktuellt/index.html")))
      entries = index.css(".news-list > li")
      assert_equal ["Välkommen till klubben", "En dag i dojon"], entries.map { |entry| entry.at_css("h2").text }
      assert_equal "/preview/foreningen/aktuellt/2026-12-01-ny-medlem/", entries.first.at_css("h2 a")["href"]
      assert_equal "2026-12-01", entries.first.at_css("time")["datetime"][0, 10]
      assert_includes entries.first.text, "Vi välkomnar en ny medlem."
      assert_includes index.css(".site-nav").text, "Händelser"
      assert_equal 1, index.css('.site-nav a[href="/preview/foreningen/aktuellt/"]').length
      assert_equal 1, index.css('.site-nav a[href="/preview/foreningen/handelser/"]').length
      assert_equal "Kommande händelser", Nokogiri::HTML(File.read(File.join(destination, "foreningen/handelser/index.html"))).at_css("h1").text

      article_path = File.join(destination, "foreningen/aktuellt/2026-12-01-ny-medlem/index.html")
      article = Nokogiri::HTML(File.read(article_path))
      assert_equal "Händelser", article.css(".breadcrumbs a").last.text
      assert_equal "/preview/foreningen/aktuellt/", article.css(".breadcrumbs a").last["href"]
      assert_equal "1 december 2026", article.at_css(".source-note").text.delete_prefix("Publicerad ")
      assert_equal "En ny medlem i dojon", article.at_css(".article-images img")["alt"]
      assert_equal "/preview/assets/images/handelser-test.svg", article.at_css(".article-images img")["src"]
      assert File.file?(File.join(destination, "assets/images/handelser-test.svg"))
      no_image_article = Nokogiri::HTML(File.read(File.join(destination, "foreningen/aktuellt/2026-11-20-traff-i-dojon/index.html")))
      assert_empty no_image_article.css(".article-images img")
      assert_equal 2, site.collections.fetch("handelser").docs.length

      cms = YAML.load_file(File.join(root, ".pages.yml"), aliases: true)
      collection = cms.fetch("content").find { |entry| entry["name"] == "handelser" }
      refute_nil collection
      assert_equal "_handelser", collection.fetch("path")
      assert_equal %w[title date description body images], collection.fetch("fields").map { |field| field.fetch("name") }
    end
  end

  def test_homepage_notice_board_shows_only_recent_handelser_before_upcoming_events
    root = File.expand_path("..", __dir__)
    Dir.mktmpdir do |temporary|
      source = File.join(temporary, "source")
      FileUtils.mkdir_p(source)
      %w[_config.yml _layouts _includes _plugins _data].each do |path|
        FileUtils.cp_r(File.join(root, path), source)
      end
      FileUtils.mkdir_p(File.join(source, "_club_pages"))
      FileUtils.cp(File.join(root, "_club_pages/index.md"), File.join(source, "index.md"))
      FileUtils.mkdir_p(File.join(source, "_handelser"))
      FileUtils.mkdir_p(File.join(source, "_activities"))
      File.write(File.join(source, "_layouts/default.html"), "---\n---\n{{ content }}")
      File.write(File.join(source, "_data/groups.yml"), { "term_start" => { "date" => "" }, "groups" => {}, "exceptions" => [] }.to_yaml)
      File.write(File.join(source, "_activities/kommande-aktivitet.md"), <<~MARKDOWN)
        ---
        title: Kommande aktivitet
        event_date: "2026-12-27"
        description: En kommande aktivitet.
        ---
      MARKDOWN
      write_post(source, "ny-medlem-2026-12-26", "Ny medlem <script>alert(1)</script>", "2026-12-26",
                 "Vi välkomnar <script>medlem()</script>.", "Ett inlägg.")
      write_post(source, "nyhet-2026-12-12", "Fjorton dagar gammal", "2026-12-12", "En äldre sammanfattning.", "Ett äldre inlägg.")
      write_post(source, "utgangen-2026-12-11", "Femton dagar gammal", "2026-12-11", "Ska inte visas.", "Ett utgånget inlägg.")
      write_post(source, "framtida-2026-12-27", "Framtida inlägg", "2026-12-27", "Ska inte visas ännu.", "Ett framtida inlägg.")

      destination = File.join(temporary, "site")
      build(source, destination, instant: "2026-12-26T12:00:00Z")
      homepage = Nokogiri::HTML(File.read(File.join(destination, "index.html")))
      board = homepage.at_css("#anslagstavla")

      assert_equal ["Ny medlem <script>alert(1)</script>", "Fjorton dagar gammal", "Kommande aktivitet"],
                   board.css(".notice-board__post h3").map(&:text)
      assert_equal ["2026-12-26", "2026-12-12"], board.css(".notice-board__post time").first(2).map { |time| time["datetime"] }
      assert_empty board.css("script")
      assert_equal "/preview/foreningen/aktuellt/ny-medlem-2026-12-26/", board.css(".notice-board__post h3 a").first["href"]
      assert_equal "/preview/foreningen/handelser/kommande-aktivitet/", board.css(".notice-board__post h3 a").last["href"]
      assert_equal 1, board.css('a[href="/preview/foreningen/aktuellt/"]').length
      assert_equal 1, board.css('a[href="/preview/foreningen/handelser/"]').length
      assert_includes board.css(".notice-board__post").first.text, "Vi välkomnar <script>medlem()</script>."

      expired_destination = File.join(temporary, "expired-site")
      build(source, expired_destination, instant: "2027-01-12T12:00:00Z")
      expired_homepage = Nokogiri::HTML(File.read(File.join(expired_destination, "index.html")))
      assert_nil expired_homepage.at_css("#anslagstavla")
    end
  end

  private

  def build(source, destination, instant: nil)
    configuration = {
      "source" => source,
      "destination" => destination,
      "config" => File.join(source, "_config.yml"),
      "baseurl" => "/preview",
      "quiet" => true
    }
    configuration["time"] = Time.iso8601(instant) if instant
    site = Jekyll::Site.new(Jekyll.configuration(configuration))
    Dir.chdir(source) { site.process }
    site
  end

  def write_post(source, filename, title, date, description, body, images = [])
    image_frontmatter = if images.empty?
                          "images: []\n"
                        else
                          "images:\n" + images.map do |image|
                            "  - image: #{image.fetch('image')}\n    alt: #{image.fetch('alt')}\n"
                          end.join
                        end
    File.write(File.join(source, "_handelser", "#{filename}.md"), <<~MARKDOWN)
      ---
      title: #{title}
      date: "#{date}"
      description: #{description}
      #{image_frontmatter}---
      #{body}
    MARKDOWN
  end
end
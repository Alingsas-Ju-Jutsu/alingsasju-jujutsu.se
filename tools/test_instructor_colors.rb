require "fileutils"
require "minitest/autorun"
require "tmpdir"
require "yaml"
require "jekyll"
require "nokogiri"

class InstructorColorsTest < Minitest::Test
  BELT_COLORS = %w[black brown blue orange green].freeze

  def test_instructor_color_variants_render_with_the_expected_stripes
    root = File.expand_path("..", __dir__)
    striped_colors = BELT_COLORS.flat_map { |color| ["white-#{color}", "#{color}-white"] }
    instructors = (BELT_COLORS + striped_colors).map do |color|
      { "name" => color, "image" => "/portrait.jpg", "level" => "1 kyu", "color" => color }
    end
    instructors << { "name" => "default", "image" => "/portrait.jpg", "level" => "1 kyu" }

    Dir.mktmpdir do |source|
      FileUtils.mkdir_p(File.join(source, "_data"))
      FileUtils.mkdir_p(File.join(source, "_includes"))
      FileUtils.mkdir_p(File.join(source, "assets/css"))
      FileUtils.cp(File.join(root, "_includes/instructors.html"), File.join(source, "_includes"))
      FileUtils.cp(File.join(root, "assets/css/main.scss"), File.join(source, "assets/css"))
      File.write(File.join(source, "_data/instructors.yml"), YAML.dump("instructors" => instructors))
      File.write(File.join(source, "instructors.html"), "---\n---\n{% include instructors.html %}")

      destination = File.join(source, "_site")
      site = Jekyll::Site.new(Jekyll.configuration(
        "source" => source, "destination" => destination, "config" => [],
        "plugins" => [], "plugins_dir" => [], "quiet" => true
      ))
      Dir.chdir(source) { site.process }

      html = Nokogiri::HTML(File.read(File.join(destination, "instructors.html")))
      cards = html.css(".instructor-card")
      assert_equal instructors.length, cards.length
      instructors.each_with_index do |instructor, index|
        color = instructor.fetch("color", "black")
        card = cards[index]
        assert_includes card["class"].split, "instructor-card--#{color}"
        if color.include?("-")
          assert_includes card["class"].split, "instructor-card--striped"
        else
          refute_includes card["class"].split, "instructor-card--striped"
        end
        assert_equal instructor.fetch("name"), card.at_css(".instructor-card__name-text").text
        assert_equal instructor.fetch("level"), card.at_css(".instructor-card__level-text").text
      end

      css = File.read(File.join(destination, "assets/css/main.css"))
      striped_colors.each do |color|
        assert_includes css, ".instructor-card--#{color}"
      end
      assert_includes css, "linear-gradient(to right, #fff 0 33.333%, var(--instructor-color) 33.333% 66.666%, #fff 66.666% 100%)"
      assert_includes css, "linear-gradient(to right, var(--instructor-color) 0 33.333%, #fff 33.333% 66.666%, var(--instructor-color) 66.666% 100%)"
      assert_includes css, ".instructor-card--striped .instructor-card__portrait"
      assert_includes css, ".instructor-card--striped .instructor-card__description"
      assert_includes css, "border-color: transparent"
    end
  end

end
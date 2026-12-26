require "fileutils"
require "date"
require "minitest/autorun"
require "tmpdir"
require "yaml"
require "jekyll"
require "nokogiri"

class TrainingScheduleIntegrationTest < Minitest::Test
  SESSION_DESCRIPTIONS = {
    "Nybörjare" => "Upp till och med vit-gult",
    "Avancerad" => "Från gul-vitt"
  }.freeze

  def test_session_descriptions_render_on_all_schedule_pages_as_escaped_plain_text
    root = File.expand_path("..", __dir__)

    Dir.mktmpdir do |temporary|
      source = File.join(temporary, "source")
      FileUtils.mkdir_p(source)
      %w[_config.yml _layouts _includes _plugins _data].each do |path|
        FileUtils.cp_r(File.join(root, path), source)
      end
      copy_schedule_pages(root, source)
      add_description_edge_cases(source)

      destination = File.join(temporary, "site")
      build(source, destination)

      {
        "startsidan" => ["index.html", false],
        "Schema" => ["traning-praktiskt/schema/index.html", true],
        "Börja träna" => ["borja-trana/index.html", false]
      }.each do |page_name, (path, detailed)|
        document = Nokogiri::HTML(File.read(File.join(destination, path)))
        if detailed
          assert_equal ["Knattar", "Barn – Nybörjare", "Barn – Avancerad", "Vuxna"],
                       document.css(".schedule-detailed__group h3").map { |heading| heading.text.gsub(/\s+/, " ").strip },
                       "detailed card headings on #{page_name}"
          beginner_card = detailed_group(document, "Barn – Nybörjare")
          advanced_card = detailed_group(document, "Barn – Avancerad")
          assert_includes beginner_card.text, "Söndagar · Gemensam", "shared session on beginner card"
          assert_includes advanced_card.text, "Söndagar · Gemensam", "shared session on advanced card"
          assert_includes beginner_card.text, "Tisdagar · Nybörjare"
          refute_includes beginner_card.text, "Torsdagar · Avancerad"
          assert_includes advanced_card.text, "Torsdagar · Avancerad"
          refute_includes advanced_card.text, "Tisdagar · Nybörjare"
        else
          children = group(document, "Barn")
        end

        SESSION_DESCRIPTIONS.each do |label, description|
          if detailed
            child_card = detailed_group(document, "Barn – #{label}")
            rendered_description = child_card.at_css(".training-schedule__group-description")&.text
          else
            rendered_description = session(children, label).at_css(".training-schedule__session-description")&.text
          end
          assert_equal description, rendered_description,
                       "#{label} description on #{page_name}"
        end

        empty_description_session = if detailed
                                      session(detailed_group(document, "Barn – Nybörjare"), "Gemensam")
                                    else
                                      session(children, "Gemensam")
                                    end
        assert_nil empty_description_session.at_css(".training-schedule__session-description"),
                   "empty descriptions are omitted on #{page_name}"

        adults = detailed ? detailed_group(document, "Vuxna") : group(document, "Vuxna")
        escaped_session = session(adults, "Torsdagar")
        assert_equal 'Beskrivning <script>alert("test")</script> & text',
                     escaped_session.at_css(".training-schedule__session-description")&.text,
                     "text is preserved after escaping on #{page_name}"
        assert_empty escaped_session.css("script"), "descriptions must not inject markup on #{page_name}"
        assert_nil session(adults, "Söndagar").at_css(".training-schedule__session-description"),
                   "missing descriptions are omitted on #{page_name}"
      end
    end

    assert_session_descriptions_in_source(root)
    assert_optional_session_description_in_cms(root)
  end

  private

  def copy_schedule_pages(root, source)
    pages = File.join(source, "_club_pages")
    FileUtils.mkdir_p(File.join(pages, "traning-praktiskt"))
    FileUtils.cp(File.join(root, "_club_pages/index.md"), pages)
    FileUtils.cp(File.join(root, "_club_pages/traning-praktiskt/schema.md"), File.join(pages, "traning-praktiskt"))
    FileUtils.cp(File.join(root, "_club_pages/borja-trana.md"), pages)
  end

  def add_description_edge_cases(source)
    path = File.join(source, "_data/groups.yml")
    data = YAML.load_file(path, permitted_classes: [Date], aliases: true)
    data.dig("groups", "children", "sessions")[2]["description"] = ""
    data.dig("groups", "children", "sessions")[1]["description"] = SESSION_DESCRIPTIONS.fetch("Avancerad")
    data.dig("groups", "adults", "sessions")[0]["description"] = 'Beskrivning <script>alert("test")</script> & text'
    File.write(path, YAML.dump(data))
  end

  def build(source, destination)
    site = Jekyll::Site.new(Jekyll.configuration(
      "source" => source,
      "destination" => destination,
      "config" => File.join(source, "_config.yml"),
      "quiet" => true
    ))
    Dir.chdir(source) { site.process }
  end

  def group(document, name)
    document.css(".training-schedule__group").find do |entry|
      entry.at_css("h3").text.start_with?(name)
    end
  end

  def detailed_group(document, heading)
    document.css(".schedule-detailed__group").find do |entry|
      entry.at_css("h3").text.gsub(/\s+/, " ").strip == heading
    end
  end

  def session(group, label)
    group.css(".training-schedule__sessions > div").find do |entry|
      entry.at_css("dt").text.include?(label)
    end
  end

  def assert_session_descriptions_in_source(root)
    groups = YAML.load_file(File.join(root, "_data/groups.yml"), permitted_classes: [Date]).fetch("groups")
    session = groups.fetch("children").fetch("sessions").find { |entry| entry.fetch("label") == "Nybörjare" }
    assert_equal SESSION_DESCRIPTIONS.fetch("Nybörjare"), session.fetch("description")
  end

  def assert_optional_session_description_in_cms(root)
    cms = YAML.load_file(File.join(root, ".pages.yml"), aliases: true)
    schedule = cms.fetch("content").find { |entry| entry["name"] == "schedule" }
    groups = schedule.fetch("fields").find { |field| field["name"] == "groups" }
    children = groups.fetch("fields").find { |field| field["name"] == "children" }
    sessions = children.fetch("fields").find { |field| field["name"] == "sessions" }
    description = sessions.fetch("fields").find { |field| field["name"] == "description" }
    shared = sessions.fetch("fields").find { |field| field["name"] == "shared" }

    refute_nil description
    assert_equal false, description["required"]
    refute_nil shared
    assert_equal "boolean", shared["type"]
    assert_equal false, shared["required"]
  end
end
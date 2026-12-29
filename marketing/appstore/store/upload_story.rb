#!/usr/bin/env ruby
# Replaces the iPhone and iPad screenshots of the version being prepared with out/story.
#
# Nothing is submitted for review, and the live version is never touched. The pictures it replaces
# are saved to out/story_replaced first.
#
# Pass the App Store Connect key in the environment. PATH and GEM_PATH find Homebrew's fastlane:
#
#   ASC_KEY_PATH=~/Downloads/AuthKey_XXXXXXXXXX.p8 ASC_KEY_ID=XXXXXXXXXX \
#   ASC_ISSUER_ID=00000000-0000-0000-0000-000000000000 \
#   PATH="/opt/homebrew/opt/ruby/bin:$PATH" GEM_PATH="$(brew --prefix fastlane)/libexec" \
#     ruby store/upload_story.rb [--dry-run | --check-files] [--only de-DE,ja]
require "spaceship"
require "fileutils"
require "net/http"

APPSTORE = File.expand_path("..", __dir__)
STORY = File.join(APPSTORE, "out/story")
REPLACED = File.join(APPSTORE, "out/story_replaced")
BUNDLE_ID = "pl.dmq.peering"
DRY_RUN = ARGV.include?("--dry-run")
ONLY = ARGV.include?("--only") ? ARGV[ARGV.index("--only") + 1].split(",") : nil

LANGUAGES = {
  "en-US" => "en", "de-DE" => "de", "es-ES" => "es", "es-MX" => "es", "fr-FR" => "fr", "it" => "it",
  "ja" => "ja", "ko" => "ko", "pt-BR" => "pt-BR", "ru" => "ru", "zh-Hans" => "zh-Hans"
}.freeze
DEVICES = {
  "APP_IPHONE_67" => { prefix: "", count: 8, size: [1320, 2868] },
  "APP_IPAD_PRO_3GEN_129" => { prefix: "pad-", count: 4, size: [2752, 2064] }
}.freeze
EDITABLE = %w[PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY].freeze

def slides(language, device)
  folder = File.join(STORY, "#{device[:prefix]}#{language}")
  files = Dir.glob(File.join(folder, "[0-9][0-9].png")).sort
  abort "#{folder}: #{files.count} slides, expected #{device[:count]}." unless files.count == device[:count]
  files.each do |path|
    size = File.binread(path, 8, 16).unpack("N2")
    abort "#{path}: #{size.join("x")}, expected #{device[:size].join("x")}." unless size == device[:size]
  end
end

def connect
  key_path, key_id, issuer_id = ENV.values_at("ASC_KEY_PATH", "ASC_KEY_ID", "ASC_ISSUER_ID")
  if [key_path, key_id, issuer_id].any? { |value| value.nil? || value.empty? }
    abort "Set ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID (see the comment at the top)."
  end
  Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.create(
    key_id: key_id, issuer_id: issuer_id, filepath: File.expand_path(key_path)
  )
end

def screenshot_set(localization, display)
  localization.get_app_screenshot_sets.find { |set| set.screenshot_display_type == display }
end

def save(shots, folder)
  FileUtils.mkdir_p(folder)
  shots.each_with_index do |shot, index|
    url = shot.image_asset_url
    next puts("    #{shot.file_name}: never finished uploading, nothing to save") unless url

    response = Net::HTTP.get_response(URI(url))
    abort "Could not save #{shot.file_name}, so nothing here was deleted." unless response.is_a?(Net::HTTPSuccess)
    File.binwrite(File.join(folder, format("%02d_%s.png", index + 1, shot.id)), response.body)
  end
end

def replace(localization, display, files, version_name)
  set = screenshot_set(localization, display)
  existing = set ? set.app_screenshots.to_a : []
  puts "  #{localization.locale} #{display}: #{existing.count} there, #{files.count} to upload"
  return if DRY_RUN

  save(existing, File.join(REPLACED, version_name, localization.locale, display))
  set ||= localization.create_app_screenshot_set(attributes: { screenshotDisplayType: display })
  # A set holds at most ten, so the old ones have to go before the new ones fit.
  existing.each(&:delete!)
  files.each { |path| set.upload_screenshot(path: path, wait_for_processing: false) }
end

def settled(localization, display)
  20.times do
    set = screenshot_set(localization, display)
    shots = set ? set.app_screenshots.to_a : []
    return shots if shots.all? { |shot| shot.complete? || shot.error? }

    sleep 6
  end
  screenshot_set(localization, display).app_screenshots.to_a
end

def report(localization, display, files)
  shots = settled(localization, display)
  good = shots.map(&:file_name) == files.map { |path| File.basename(path) } && shots.all?(&:complete?)
  puts "  #{localization.locale} #{display}: #{good ? "ok, #{shots.count} in order" : "NOT RIGHT"}"
  return good if good

  shots.each { |shot| puts "    #{shot.file_name} #{(shot.asset_delivery_state || {})["state"]} #{shot.error_messages.join("; ")}" }
  good
end

unknown = (ONLY || []) - LANGUAGES.keys
abort "Unknown locale: #{unknown.join(", ")}." unless unknown.empty?
wanted = LANGUAGES.select { |locale, _| ONLY.nil? || ONLY.include?(locale) }
work = wanted.to_h { |locale, language| [locale, DEVICES.transform_values { |device| slides(language, device) }] }
puts "#{work.values.sum { |sets| sets.values.sum(&:count) }} slides on disk, all the right size."
exit if ARGV.include?("--check-files")

connect
app = Spaceship::ConnectAPI::App.find(BUNDLE_ID) or abort "No app #{BUNDLE_ID}."
version = app.get_edit_app_store_version or abort "No version is being prepared. Create one in App Store Connect first."
state = version.app_version_state
puts "#{app.name} #{version.version_string} (#{state})"
abort "Screenshots cannot be changed in this state." unless EDITABLE.include?(state)

localizations = version.get_app_store_version_localizations.to_h { |item| [item.locale, item] }
(localizations.keys - work.keys).each { |locale| puts "  #{locale}: left alone" }
missing = work.keys - localizations.keys
puts "  not on this version, skipped: #{missing.join(", ")}" unless missing.empty?
work = work.slice(*localizations.keys)

localizations.slice(*work.keys).each do |locale, item|
  others = item.get_app_screenshot_sets.map(&:screenshot_display_type) - DEVICES.keys
  puts "  #{locale}: also has #{others.join(", ")}, left alone" unless others.empty?
end
work.each do |locale, sets|
  sets.each { |display, files| replace(localizations[locale], display, files, version.version_string) }
end
exit if DRY_RUN

puts "\nApp Store Connect now holds:"
results = work.flat_map do |locale, sets|
  sets.map { |display, files| report(localizations[locale], display, files) }
end
abort "Some sets are not right, see above. Running this again replaces them." unless results.all?

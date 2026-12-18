# App Store setup for Solar Energy Meter 1.0.0, raw API (no deliver), then a
# read-back of every field against ios/fastlane/metadata.
#
# --write sets:
#   * version string 1.0 -> 1.0.0 (the record was created as "1.0"; the build's
#     CFBundleShortVersionString is 1.0.0 and must match)
#   * listing text for en-GB AND en-US: appInfoLocalization (name, subtitle,
#     privacy URL) and appStoreVersionLocalization (description, keywords,
#     promo, support and marketing URLs). What's New is NOT written: a first
#     version has none (release_notes.txt stays for 1.0.1+).
#   * copyright, categories (primary/secondary from the metadata files)
#   * App Review details (contact, notes, no demo account)
#   * age rating declaration from ios/fastlane/age_rating.json (-> 4+)
#   * content rights: DOES_NOT_USE_THIRD_PARTY_CONTENT
#   * price GBP 2.99 with base territory GBR (Apple equalises the rest)
#   * availability: every territory EXCEPT China mainland (founder, 18 Dec 2026)
# Release type is left as the record has it (AFTER_APPROVAL). Nothing attaches
# a build or submits anything.
#
#   GEM_HOME=/opt/homebrew/Cellar/fastlane/2.237.0/libexec \
#   GEM_PATH=$GEM_HOME /opt/homebrew/opt/ruby/bin/ruby tools/publish/asc_app_setup.rb [--write]
require_relative "asc"

APP_ID = "6848908797"
VERSION = "1.0.0"
CONTENT_RIGHTS = "DOES_NOT_USE_THIRD_PARTY_CONTENT"
LOCALES = %w[en-GB en-US].freeze
PRICE = "2.99"
BASE_TERRITORY = "GBR"
EXCLUDED = %w[CHN].freeze
REPO = File.expand_path("../..", __dir__)
META = "#{REPO}/ios/fastlane/metadata"
WRITE = ARGV.include?("--write")

AGE = JSON.parse(File.read("#{REPO}/ios/fastlane/age_rating.json")).reject { |k, _| k.start_with?("_") }
# age_rating.json carries the legacy "ageRatingOverride"; the 2026 attribute is
# ageRatingOverrideV2. Send only what the declaration accepts.
AGE.delete("ageRatingOverride")
AGE["ageRatingOverrideV2"] = "NONE"
# Required by the 2026 questionnaire but absent from age_rating.json.
AGE["socialMedia"] = false unless AGE.key?("socialMedia")
# Added to the questionnaire after age_rating.json was written (seen unanswered
# 18 Dec 2026). No dating features; location never leaves the device.
AGE["datingAndRelationships"] = false unless AGE.key?("datingAndRelationships")
AGE["sharedLocation"] = false unless AGE.key?("sharedLocation")
AGE_NULLABLE = %w[kidsAgeBand developerAgeRatingInfoUrl gracRatingClassificationNumber
                  socialMediaAgeRestricted koreaAgeRatingOverride].freeze

def h1(t) = puts("\n== #{t} ==")

def all_pages(path)
  out = []
  incl = []
  while path
    code, body = ASC.get(path)
    ASC.expect!(code, body, 200, context: "GET #{path}")
    out.concat(body["data"] || [])
    incl.concat(body["included"] || [])
    path = body.dig("links", "next")
  end
  [out, incl]
end

def manual_prices
  code, body = ASC.get("/v1/appPriceSchedules/#{APP_ID}/manualPrices?include=appPricePoint,territory&limit=10")
  return nil unless code == 200 && body["data"]&.any?

  pts = (body["included"] || []).select { |i| i["type"] == "appPricePoints" }
  { count: body["data"].size, price: pts.first&.dig("attributes", "customerPrice"),
    territory: body["data"].first.dig("relationships", "territory", "data", "id") }
end

def base_territory
  code, body = ASC.get("/v1/appPriceSchedules/#{APP_ID}/baseTerritory")
  code == 200 ? body.dig("data", "id") : nil
end

def equalised(territories)
  q = territories.join(",")
  code, body = ASC.get("/v1/appPriceSchedules/#{APP_ID}/automaticPrices?filter[territory]=#{q}&include=appPricePoint,territory&limit=50")
  return {} unless code == 200

  pts = (body["included"] || []).select { |i| i["type"] == "appPricePoints" }.to_h { |p| [p["id"], p] }
  terrs = (body["included"] || []).select { |i| i["type"] == "territories" }.to_h { |t| [t["id"], t] }
  (body["data"] || []).to_h do |ap|
    t = ap.dig("relationships", "territory", "data", "id")
    pp = pts[ap.dig("relationships", "appPricePoint", "data", "id")]
    [t, "#{terrs.dig(t, 'attributes', 'currency')} #{pp&.dig('attributes', 'customerPrice')}"]
  end
end

def availability
  code, body = ASC.get("/v1/apps/#{APP_ID}/appAvailabilityV2")
  return nil unless code == 200

  aid = body.dig("data", "id")
  terrs, = all_pages("/v2/appAvailabilities/#{aid}/territoryAvailabilities?include=territory&limit=200")
  unavailable = terrs.reject { |t| t.dig("attributes", "available") }
                     .map { |t| t.dig("relationships", "territory", "data", "id") }
  { new: body.dig("data", "attributes", "availableInNewTerritories"),
    available: terrs.count { |t| t.dig("attributes", "available") }, total: terrs.size,
    unavailable: unavailable.sort }
end

def file(rel) = File.read("#{META}/#{rel}").strip

$ok = true
def check(label, live, want)
  same = live.to_s.strip == want.to_s.strip
  $ok &&= same
  shown = live.to_s.length > 70 ? "#{live.to_s[0, 67].inspect}... (#{live.to_s.length} chars)" : live.inspect
  puts "  #{same ? 'ok      ' : 'MISMATCH'} #{label}: #{shown}"
end

# ------------------------------------------------------------------ lookups
code, body = ASC.get("/v1/apps/#{APP_ID}/appInfos")
ASC.expect!(code, body, 200, context: "listing appInfos")
info = body["data"].find { |i| i.dig("attributes", "state") != "READY_FOR_DISTRIBUTION" } or abort "no editable appInfo"
info_id = info["id"]

code, body = ASC.get("/v1/apps/#{APP_ID}/appStoreVersions?filter[platform]=IOS")
ASC.expect!(code, body, 200, context: "finding the iOS version")
editable = body["data"].select { |v| %w[PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED].include?(v.dig("attributes", "appStoreState")) }
abort "expected one editable iOS version, found #{editable.size}" unless editable.size == 1
version = editable.first
vid = version["id"]

# ------------------------------------------------------------------- writes
if WRITE
  h1 "version string"
  if version.dig("attributes", "versionString") == VERSION
    puts "  already #{VERSION}"
  else
    code, res = ASC.patch("/v1/appStoreVersions/#{vid}", { data: { type: "appStoreVersions", id: vid,
      attributes: { versionString: VERSION } } })
    ASC.expect!(code, res, 200, context: "setting versionString")
    puts "  #{version.dig('attributes', 'versionString')} -> #{VERSION}"
  end

  h1 "listing text"
  code, body = ASC.get("/v1/appInfos/#{info_id}/appInfoLocalizations")
  ASC.expect!(code, body, 200, context: "listing appInfoLocalizations")
  infolocs = body["data"]
  code, body = ASC.get("/v1/appStoreVersions/#{vid}/appStoreVersionLocalizations")
  ASC.expect!(code, body, 200, context: "listing version localizations")

  LOCALES.each do |loc|
    iattrs = { name: file("#{loc}/name.txt"), subtitle: file("#{loc}/subtitle.txt"),
               privacyPolicyUrl: file("#{loc}/privacy_url.txt") }
    il = infolocs.find { |l| l.dig("attributes", "locale") == loc }
    if il
      code, res = ASC.patch("/v1/appInfoLocalizations/#{il['id']}",
                            { data: { type: "appInfoLocalizations", id: il["id"], attributes: iattrs } })
      ASC.expect!(code, res, 200, context: "patching #{loc} appInfoLocalization")
    else
      code, res = ASC.post("/v1/appInfoLocalizations", { data: { type: "appInfoLocalizations",
        attributes: iattrs.merge(locale: loc),
        relationships: { appInfo: { data: { type: "appInfos", id: info_id } } } } })
      ASC.expect!(code, res, 201, context: "creating #{loc} appInfoLocalization")
    end

    vattrs = { description: file("#{loc}/description.txt"), keywords: file("#{loc}/keywords.txt"),
               promotionalText: file("#{loc}/promotional_text.txt"),
               marketingUrl: file("#{loc}/marketing_url.txt"), supportUrl: file("#{loc}/support_url.txt") }
    # Creating a locale's appInfoLocalization auto-creates its (empty) version
    # localization, so re-read rather than trust the list from before.
    code, body = ASC.get("/v1/appStoreVersions/#{vid}/appStoreVersionLocalizations")
    ASC.expect!(code, body, 200, context: "re-listing version localizations")
    vl = body["data"].find { |l| l.dig("attributes", "locale") == loc }
    if vl
      code, res = ASC.patch("/v1/appStoreVersionLocalizations/#{vl['id']}",
                            { data: { type: "appStoreVersionLocalizations", id: vl["id"], attributes: vattrs } })
      ASC.expect!(code, res, 200, context: "patching #{loc} version localization")
    else
      code, res = ASC.post("/v1/appStoreVersionLocalizations", { data: { type: "appStoreVersionLocalizations",
        attributes: vattrs.merge(locale: loc),
        relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: vid } } } } })
      ASC.expect!(code, res, 201, context: "creating #{loc} version localization")
    end
    puts "  #{loc}: appInfoLocalization + version localization written"
  end

  code, res = ASC.patch("/v1/appStoreVersions/#{vid}",
                        { data: { type: "appStoreVersions", id: vid, attributes: { copyright: file("copyright.txt") } } })
  ASC.expect!(code, res, 200, context: "setting copyright")
  puts "  copyright written"

  h1 "categories"
  code, res = ASC.patch("/v1/appInfos/#{info_id}", { data: { type: "appInfos", id: info_id, relationships: {
    primaryCategory: { data: { type: "appCategories", id: file("primary_category.txt") } },
    secondaryCategory: { data: { type: "appCategories", id: file("secondary_category.txt") } } } } })
  ASC.expect!(code, res, 200, context: "setting categories")
  puts "  #{file('primary_category.txt')} / #{file('secondary_category.txt')}"

  h1 "review details"
  rattrs = { contactFirstName: file("review_information/first_name.txt"),
             contactLastName: file("review_information/last_name.txt"),
             contactPhone: file("review_information/phone_number.txt"),
             contactEmail: file("review_information/email_address.txt"),
             notes: file("review_information/notes.txt"), demoAccountRequired: false }
  code, body = ASC.get("/v1/appStoreVersions/#{vid}/appStoreReviewDetail")
  if code == 200 && body["data"]
    rid = body["data"]["id"]
    code, res = ASC.patch("/v1/appStoreReviewDetails/#{rid}", { data: { type: "appStoreReviewDetails", id: rid, attributes: rattrs } })
    ASC.expect!(code, res, 200, context: "patching review details")
  else
    code, res = ASC.post("/v1/appStoreReviewDetails", { data: { type: "appStoreReviewDetails", attributes: rattrs,
      relationships: { appStoreVersion: { data: { type: "appStoreVersions", id: vid } } } } })
    ASC.expect!(code, res, 201, context: "creating review details")
  end
  puts "  written (notes #{rattrs[:notes].length} chars)"

  h1 "age rating declaration"
  code, res = ASC.patch("/v1/ageRatingDeclarations/#{info_id}",
                        { data: { type: "ageRatingDeclarations", id: info_id, attributes: AGE } })
  ASC.expect!(code, res, 200, context: "patching the age rating declaration")
  puts "  written (#{AGE.size} attributes)"

  h1 "content rights"
  code, res = ASC.patch("/v1/apps/#{APP_ID}",
                        { data: { type: "apps", id: APP_ID, attributes: { contentRightsDeclaration: CONTENT_RIGHTS } } })
  ASC.expect!(code, res, 200, context: "setting content rights")
  puts "  #{CONTENT_RIGHTS}"

  h1 "price (#{BASE_TERRITORY} #{PRICE})"
  live = manual_prices
  if live && live[:price] == PRICE && base_territory == BASE_TERRITORY
    puts "  already #{BASE_TERRITORY} #{PRICE}"
  else
    pts, = all_pages("/v1/apps/#{APP_ID}/appPricePoints?filter[territory]=#{BASE_TERRITORY}&limit=200")
    pt = pts.find { |p| p.dig("attributes", "customerPrice") == PRICE } or abort "no #{BASE_TERRITORY} price point #{PRICE}"
    code, res = ASC.post("/v1/appPriceSchedules", {
      data: { type: "appPriceSchedules",
              relationships: { app: { data: { type: "apps", id: APP_ID } },
                               baseTerritory: { data: { type: "territories", id: BASE_TERRITORY } },
                               manualPrices: { data: [{ type: "appPrices", id: "${price}" }] } } },
      included: [{ type: "appPrices", id: "${price}", attributes: { startDate: nil },
                   relationships: { appPricePoint: { data: { type: "appPricePoints", id: pt["id"] } } } }]
    })
    ASC.expect!(code, res, 201, context: "setting the app price")
    puts "  written (price point #{pt['id']})"
  end

  h1 "availability (all except #{EXCLUDED.join(', ')})"
  live = availability
  if live
    puts "  already set: #{live[:available]}/#{live[:total]} available, unavailable=#{live[:unavailable].inspect} " \
         "(changing it on an existing record is console-only)"
  else
    terrs, = all_pages("/v1/territories?limit=200")
    ids = terrs.map { |t| t["id"] }
    EXCLUDED.each { |x| abort "territory #{x} not in /v1/territories" unless ids.include?(x) }
    code, res = ASC.post("/v2/appAvailabilities", {
      data: { type: "appAvailabilities", attributes: { availableInNewTerritories: true },
              relationships: { app: { data: { type: "apps", id: APP_ID } },
                               territoryAvailabilities: { data: ids.map { |t| { type: "territoryAvailabilities", id: "${#{t}}" } } } } },
      included: ids.map { |t| { type: "territoryAvailabilities", id: "${#{t}}",
                                attributes: { available: !EXCLUDED.include?(t) },
                                relationships: { territory: { data: { type: "territories", id: t } } } } }
    })
    ASC.expect!(code, res, 201, context: "setting availability")
    puts "  written for #{ids.size} territories (#{EXCLUDED.size} excluded)"
  end
end

# ---------------------------------------------------------------- read-back
h1 "age rating (appInfo #{info_id})"
code, body = ASC.get("/v1/ageRatingDeclarations/#{info_id}")
code, body = ASC.get("/v1/appInfos/#{info_id}/ageRatingDeclaration") unless code == 200
ASC.expect!(code, body, 200, context: "reading the age rating declaration")
a = body.dig("data", "attributes")
nulls = a.select { |k, v| v.nil? && !AGE_NULLABLE.include?(k) }.keys
diff = AGE.reject { |k, v| a[k] == v }.keys
puts "  unanswered: #{nulls.empty? ? 'none' : nulls.join(', ')}"
puts "  differs from age_rating.json: #{diff.empty? ? 'none' : diff.join(', ')}"
$ok &&= nulls.empty? && diff.empty?
code, body = ASC.get("/v1/appInfos/#{info_id}")
puts "  computed appStoreAgeRating: #{body.dig('data', 'attributes', 'appStoreAgeRating').inspect}"

h1 "app"
code, body = ASC.get("/v1/apps/#{APP_ID}")
check("contentRightsDeclaration", body.dig("data", "attributes", "contentRightsDeclaration"), CONTENT_RIGHTS)

h1 "price and availability"
price = manual_prices
bt = base_territory
puts "  manual price: #{price ? "#{price[:territory]} #{price[:price]} (#{price[:count]} manual price)" : 'NOT SET'}; base territory #{bt.inspect}"
$ok &&= price && price[:price] == PRICE && price[:territory] == BASE_TERRITORY && bt == BASE_TERRITORY
eq = equalised(%w[USA FRA DEU IRL NLD ESP ITA CAN AUS JPN])
puts "  equalised: #{eq.empty? ? 'none returned' : eq.map { |t, p| "#{t} #{p}" }.join(', ')}"
avail = availability
if avail
  puts "  availability: #{avail[:available]}/#{avail[:total]} territories, unavailable=#{avail[:unavailable].inspect}, " \
       "availableInNewTerritories=#{avail[:new]}"
  $ok &&= avail[:unavailable] == EXCLUDED.sort && avail[:total] >= 175
else
  puts "  availability: NOT SET"
  $ok = false
end

h1 "appInfo categories"
code, body = ASC.get("/v1/appInfos/#{info_id}?include=primaryCategory,secondaryCategory")
ASC.expect!(code, body, 200, context: "reading appInfo")
check("primary category", body.dig("data", "relationships", "primaryCategory", "data", "id"), file("primary_category.txt"))
check("secondary category", body.dig("data", "relationships", "secondaryCategory", "data", "id"), file("secondary_category.txt"))

code, body = ASC.get("/v1/appInfos/#{info_id}/appInfoLocalizations")
ASC.expect!(code, body, 200, context: "reading appInfoLocalizations")
infolocs = body["data"]
code, body = ASC.get("/v1/appStoreVersions/#{vid}")
va = body.dig("data", "attributes")
code, body = ASC.get("/v1/appStoreVersions/#{vid}/appStoreVersionLocalizations")
verlocs = body["data"]
puts "  appInfo locales: #{infolocs.map { |l| l.dig('attributes', 'locale') }.sort.join(', ')}; " \
     "version locales: #{verlocs.map { |l| l.dig('attributes', 'locale') }.sort.join(', ')}"
LOCALES.each do |loc|
  h1 "#{loc}"
  il = infolocs.find { |l| l.dig("attributes", "locale") == loc }&.fetch("attributes") || {}
  check("name", il["name"], file("#{loc}/name.txt"))
  check("subtitle", il["subtitle"], file("#{loc}/subtitle.txt"))
  check("privacyPolicyUrl", il["privacyPolicyUrl"], file("#{loc}/privacy_url.txt"))
  vl = verlocs.find { |l| l.dig("attributes", "locale") == loc }&.fetch("attributes") || {}
  check("description", vl["description"], file("#{loc}/description.txt"))
  check("keywords", vl["keywords"], file("#{loc}/keywords.txt"))
  check("promotionalText", vl["promotionalText"], file("#{loc}/promotional_text.txt"))
  check("marketingUrl", vl["marketingUrl"], file("#{loc}/marketing_url.txt"))
  check("supportUrl", vl["supportUrl"], file("#{loc}/support_url.txt"))
  puts "  whatsNew: #{vl['whatsNew'].inspect} (not editable on a first version)"
end

h1 "version (#{vid})"
puts "  versionString: #{va['versionString']}  state: #{va['appStoreState']}  platform: #{va['platform']}  releaseType: #{va['releaseType']}"
$ok &&= va["versionString"] == VERSION
check("copyright", va["copyright"], file("copyright.txt"))
code, body = ASC.get("/v1/appStoreVersions/#{vid}/build")
puts "  build attached: #{body&.dig('data') ? body.dig('data', 'attributes', 'version') : 'none'}"

h1 "review details"
code, body = ASC.get("/v1/appStoreVersions/#{vid}/appStoreReviewDetail")
ASC.expect!(code, body, 200, context: "reading review details")
rd = body.dig("data", "attributes") || {}
check("contactFirstName", rd["contactFirstName"], file("review_information/first_name.txt"))
check("contactLastName", rd["contactLastName"], file("review_information/last_name.txt"))
check("contactPhone", rd["contactPhone"], file("review_information/phone_number.txt"))
check("contactEmail", rd["contactEmail"], file("review_information/email_address.txt"))
check("notes", rd["notes"], file("review_information/notes.txt"))
check("demoAccountRequired", rd["demoAccountRequired"], "false")
puts "  notes length: #{rd['notes'].to_s.length}/4000"

abort "\nOne or more fields do not match." unless $ok
puts "\nEvery field matches the metadata files."

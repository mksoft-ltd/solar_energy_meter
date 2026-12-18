# Stage (and with --submit, send) Solar Energy Meter 1.0.0 for App Review.
#
#   (no flag)  create or reuse the open iOS reviewSubmission, add version 1.0.0
#              as its item, print every remaining blocker, submit NOTHING
#   --submit   same, then PATCH submitted:true, but only if the submission holds
#              exactly ONE item and it is this version (paid app, no IAP), the
#              build is attached and VALID, and the privacy and support URLs
#              answer 200 right now. Reads the state back afterwards.
#
# If the item POST 409s, Apple's associatedErrors list every unmet requirement
# (store-publisher memory: asc-submission-preflight-via-409). The privacy
# nutrition label (APP_DATA_USAGES_REQUIRED) has no API: publish it in the
# console (App Privacy > Data Not Collected > Publish), then rerun.
#
#   GEM_HOME=/opt/homebrew/Cellar/fastlane/2.237.0/libexec \
#   GEM_PATH=$GEM_HOME /opt/homebrew/opt/ruby/bin/ruby tools/publish/asc_submit.rb [--submit]
require_relative "asc"

APP_ID = "6848908797"
VERSION = "1.0.0"
REPO = File.expand_path("../..", __dir__)
META = "#{REPO}/ios/fastlane/metadata"
SUBMIT = ARGV.include?("--submit")

def h1(t) = puts("\n== #{t} ==")

def url_status(url)
  uri = URI(url)
  res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |h| h.get(uri.request_uri) }
  "#{res.code} #{res['content-type']}"
rescue StandardError => e
  "ERR #{e.class}"
end

code, body = ASC.get("/v1/apps/#{APP_ID}/appStoreVersions?filter[platform]=IOS&filter[versionString]=#{VERSION}")
ASC.expect!(code, body, 200, context: "finding version")
version = body["data"].first or abort "no IOS version #{VERSION}"
vid = version["id"]
h1 "version #{VERSION}"
puts "  #{vid} state=#{version.dig('attributes', 'appStoreState')}"

code, body = ASC.get("/v1/appStoreVersions/#{vid}/build")
build = body&.dig("data") or abort "no build attached: run asc_attach_build.rb"
code, b = ASC.get("/v1/builds/#{build['id']}")
bstate = b.dig("data", "attributes", "processingState")
puts "  build #{b.dig('data', 'attributes', 'version')} #{bstate} usesNonExemptEncryption=#{b.dig('data', 'attributes', 'usesNonExemptEncryption').inspect}"
abort "build is #{bstate}, not VALID" unless bstate == "VALID"

h1 "review submission"
code, body = ASC.get("/v1/reviewSubmissions?filter[app]=#{APP_ID}&filter[platform]=IOS&limit=20")
ASC.expect!(code, body, 200, context: "listing submissions")
open_sub = body["data"].find { |s| %w[READY_FOR_REVIEW UNRESOLVED_ISSUES].include?(s.dig("attributes", "state")) }
active = body["data"].find { |s| %w[WAITING_FOR_REVIEW IN_REVIEW].include?(s.dig("attributes", "state")) }
if active
  puts "  already #{active.dig('attributes', 'state')}: #{active['id']} (nothing to do)"
  exit 0
end
if open_sub
  sid = open_sub["id"]
  puts "  reusing #{sid} (#{open_sub.dig('attributes', 'state')})"
else
  code, res = ASC.post("/v1/reviewSubmissions", { data: { type: "reviewSubmissions", attributes: { platform: "IOS" },
    relationships: { app: { data: { type: "apps", id: APP_ID } } } } })
  ASC.expect!(code, res, 201, context: "creating review submission")
  sid = res.dig("data", "id")
  puts "  created #{sid}"
end

def items(sid)
  code, body = ASC.get("/v1/reviewSubmissions/#{sid}/items?include=appStoreVersion&limit=50")
  ASC.expect!(code, body, 200, context: "listing submission items")
  body["data"]
end

current = items(sid)
has_version = current.any? { |i| i.dig("relationships", "appStoreVersion", "data", "id") == vid }
blockers = []
unless has_version
  # A version already in READY_FOR_REVIEW is in a submission; re-adding gives a
  # misleading NOT_ALLOWED (store-publisher memory). The version is still
  # PREPARE_FOR_SUBMISSION here, so the POST is the right move.
  code, res = ASC.post("/v1/reviewSubmissionItems", { data: { type: "reviewSubmissionItems",
    relationships: { reviewSubmission: { data: { type: "reviewSubmissions", id: sid } },
                     appStoreVersion: { data: { type: "appStoreVersions", id: vid } } } } })
  if code == 201
    puts "  version added as item #{res.dig('data', 'id')}"
  else
    puts "  item POST HTTP #{code}: version NOT added. Blockers:"
    (res["errors"] || []).each do |e|
      puts "    #{e['code']}: #{e['detail']}"
      (e.dig("meta", "associatedErrors") || {}).each do |resource, errs|
        errs.each do |x|
          puts "    - #{resource}: #{x['code']} #{x['detail']}"
          blockers << x["code"]
        end
      end
    end
    blockers << "ITEM_NOT_ADDED"
  end
end

current = items(sid)
puts "  items now: #{current.size} -> " +
     current.map { |i| "#{i['id']} state=#{i.dig('attributes', 'state')} version=#{i.dig('relationships', 'appStoreVersion', 'data', 'id').inspect}" }.join("; ")
code, s = ASC.get("/v1/reviewSubmissions/#{sid}")
puts "  submission state: #{s.dig('data', 'attributes', 'state')}"

h1 "urls (live now)"
privacy = File.read("#{META}/en-GB/privacy_url.txt").strip
support = File.read("#{META}/en-GB/support_url.txt").strip
ps, ss = url_status(privacy), url_status(support)
puts "  privacy #{privacy}: #{ps}"
puts "  support #{support}: #{ss}"

unless SUBMIT
  puts "\nStaged only (no --submit)."
  exit(blockers.empty? ? 0 : 2)
end

h1 "submit"
abort "  refusing: blockers remain #{blockers.uniq.inspect}" unless blockers.empty?
abort "  refusing: expected exactly 1 item (the version), found #{current.size}" unless current.size == 1 &&
  current.first.dig("relationships", "appStoreVersion", "data", "id") == vid
abort "  refusing: privacy URL is #{ps}" unless ps.start_with?("200") && ps.include?("text/html")
abort "  refusing: support URL is #{ss}" unless ss.start_with?("200")
code, res = ASC.patch("/v1/reviewSubmissions/#{sid}", { data: { type: "reviewSubmissions", id: sid, attributes: { submitted: true } } })
ASC.expect!(code, res, 200, context: "submitting")
sleep 5
code, s = ASC.get("/v1/reviewSubmissions/#{sid}")
code, v = ASC.get("/v1/appStoreVersions/#{vid}")
puts "  submission #{sid}: #{s.dig('data', 'attributes', 'state')}; version: #{v.dig('data', 'attributes', 'appStoreState')}"

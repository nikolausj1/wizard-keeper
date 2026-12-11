#!/usr/bin/env ruby
# App Store Connect API helper: one signed request per call.
#
#   set -a; source ~/.secrets/api-keys.env; set +a
#   ruby tools/asc.rb GET '/v1/apps/6845878308?fields[apps]=name'
#   ruby tools/asc.rb PATCH /v1/appStoreVersionLocalizations/<id> body.json
#
# Needs ASC_KEY_ID and ASC_ISSUER_ID in the environment. They live in
# ~/.secrets/api-keys.env and never in this repository, which is public. The
# key itself is ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8 (or
# ASC_KEY_PATH). The response body goes to stdout and "== METHOD PATH ->
# status" to stderr, so `... 2>/dev/null | python3 -m json.tool` reads the body
# alone. Exits 1 on an HTTP error. Prints neither the key nor the token.
#
# Used for the 1.0 release to fill in the listing, upload screenshots, create
# the App Store provisioning profile and attach the build; see STATUS.md,
# Lessons, and tools/upload_store_screenshots.py.
require 'openssl'; require 'json'; require 'base64'; require 'net/http'; require 'uri'

key_id = ENV['ASC_KEY_ID'].to_s
issuer = ENV['ASC_ISSUER_ID'].to_s
if key_id.empty? || issuer.empty?
  abort 'ASC_KEY_ID and ASC_ISSUER_ID are not set: run `set -a; source ~/.secrets/api-keys.env; set +a` first.'
end
key_path = ENV['ASC_KEY_PATH'] || File.expand_path("~/.appstoreconnect/private_keys/AuthKey_#{key_id}.p8")
key = OpenSSL::PKey::EC.new(File.read(key_path))

b64 = ->(s) { Base64.urlsafe_encode64(s).delete('=') }
header = b64.(JSON.generate({ alg: 'ES256', kid: key_id, typ: 'JWT' }))
now = Time.now.to_i
payload = b64.(JSON.generate({ iss: issuer, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' }))
der = key.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest("#{header}.#{payload}"))
raw = OpenSSL::ASN1.decode(der).value.map { |i| i.value.to_s(2).rjust(32, "\x00".b)[-32, 32] }.join
token = "#{header}.#{payload}.#{b64.(raw)}"

method, path, body_file = ARGV
abort 'usage: ruby tools/asc.rb GET|POST|PATCH|DELETE /v1/... [body.json]' unless method && path
uri = URI("https://api.appstoreconnect.apple.com#{path}")
klass = { 'GET' => Net::HTTP::Get, 'POST' => Net::HTTP::Post, 'PATCH' => Net::HTTP::Patch,
          'DELETE' => Net::HTTP::Delete }.fetch(method)
req = klass.new(uri)
req['Authorization'] = "Bearer #{token}"
if body_file
  req['Content-Type'] = 'application/json'
  req.body = File.read(body_file)
end
res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
STDERR.puts "== #{method} #{path} -> #{res.code}"
puts(res.body.to_s.empty? ? '{}' : res.body)
exit(res.code.to_i >= 400 ? 1 : 0)

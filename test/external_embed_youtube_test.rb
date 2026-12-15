# frozen_string_literal: true

require "test_helper"
require "json"

class ExternalEmbedYouTubeTest < Minitest::Test
  VIDEO_ID = "dQw4w9WgXcQ"
  CANONICAL_URL = "https://www.youtube.com/watch?v=#{VIDEO_ID}".freeze
  MAXRES_URL = "https://i.ytimg.com/vi/#{VIDEO_ID}/maxresdefault.jpg".freeze
  SD_URL = "https://i.ytimg.com/vi/#{VIDEO_ID}/sddefault.jpg".freeze
  HQ_URL = "https://i.ytimg.com/vi/#{VIDEO_ID}/hqdefault.jpg".freeze

  def setup
    @calls = []
    config = RecordingStudio::ExternalEmbed.configuration
    config.resolver = ->(host) { host == "i.ytimg.com" ? ["1.1.1.1"] : ["8.8.8.8"] }
    config.cache = nil
    config.cache_ttl = 12.hours
    stub_images { |_uri| [200, jpeg(1280, 720)] }
  end

  def teardown
    config = RecordingStudio::ExternalEmbed.configuration
    config.http = nil
    config.resolver = nil
    config.cache = nil
    config.cache_ttl = 12.hours
  end

  def test_maxres_is_kept_when_that_image_exists
    embed = resolve_watch

    assert_equal "Song", embed.title
    assert_equal "Rick", embed.author_name
    assert_nil embed.description
    assert_nil embed.duration
    assert_equal MAXRES_URL, embed.thumbnail_url
    assert_equal :fetched, embed.metadata_status
    assert_equal Rational(16, 9), embed.aspect_ratio
    assert_equal ["/oembed", "/vi/#{VIDEO_ID}/maxresdefault.jpg"], @calls.map(&:path)
    query = URI.decode_www_form(@calls.fetch(0).query).to_h
    assert_equal CANONICAL_URL, query["url"]
    assert_equal "json", query["format"]
    refute query.key?("width")
    assert_equal "www.youtube.com", @calls.fetch(0).host
  end

  def test_sd_is_used_when_maxres_is_the_placeholder
    stub_images do |uri|
      size = uri.path.include?("sddefault") ? [640, 480] : [120, 90]
      [200, jpeg(*size)]
    end

    embed = resolve_watch

    assert_equal SD_URL, embed.thumbnail_url
    assert_nil embed.description
    assert_nil embed.duration
    names = @calls.drop(1).map { |uri| File.basename(uri.path) }
    assert_equal %w[maxresdefault.jpg sddefault.jpg], names
  end

  def test_hq_is_used_when_only_that_size_is_real
    stub_images do |uri|
      size = uri.path.include?("hqdefault") ? [480, 360] : [120, 90]
      [200, jpeg(*size)]
    end

    embed = resolve_watch

    assert_equal HQ_URL, embed.thumbnail_url
    assert_nil embed.description
    assert_nil embed.duration
    names = @calls.drop(1).map { |uri| File.basename(uri.path) }
    assert_equal %w[maxresdefault.jpg sddefault.jpg hqdefault.jpg], names
  end

  def test_a_placeholder_for_every_size_does_not_become_the_thumbnail
    stub_images { |_uri| [200, jpeg(120, 90)] }

    embed = resolve_watch

    assert_nil embed.thumbnail_url
    assert_nil embed.description
    assert_nil embed.duration
    assert_equal :fetched, embed.metadata_status
    assert_equal 4, @calls.size
  end

  def test_a_failed_oembed_lookup_does_not_probe_thumbnails
    RecordingStudio::ExternalEmbed.configuration.http = lambda do |uri|
      @calls << uri
      [500, "nope"]
    end

    embed = resolve_watch

    assert_equal HQ_URL, embed.thumbnail_url
    assert_nil embed.title
    assert_nil embed.description
    assert_nil embed.duration
    assert_equal :transient_failure, embed.metadata_status
    assert_equal true, embed.metadata_retryable?
    assert_equal ["/oembed"], @calls.map(&:path)
  end

  def test_thumbnail_probes_refuse_a_private_address
    RecordingStudio::ExternalEmbed.configuration.resolver = lambda do |host|
      host == "i.ytimg.com" ? ["127.0.0.1"] : ["8.8.8.8"]
    end
    RecordingStudio::ExternalEmbed.configuration.http = lambda do |uri|
      flunk "private thumbnail hosts must not be fetched" if uri.host == "i.ytimg.com"

      @calls << uri
      [200, oembed_body.to_json]
    end

    embed = resolve_watch

    assert_equal "Song", embed.title
    assert_equal HQ_URL, embed.thumbnail_url
    assert_nil embed.description
    assert_nil embed.duration
    assert_equal ["www.youtube.com"], @calls.map(&:host)
  end

  def test_the_chosen_thumbnail_is_cached_with_the_lookup
    cache = RememberingCache.new
    RecordingStudio::ExternalEmbed.configuration.cache = cache

    first = resolve_watch
    RecordingStudio::ExternalEmbed.configuration.http = ->(_uri) { flunk "cached lookup must not fetch" }
    second = resolve_watch

    assert_equal MAXRES_URL, first.thumbnail_url
    assert_equal MAXRES_URL, second.thumbnail_url
    assert_nil second.description
    assert_nil second.duration
    assert_equal :fetched, second.metadata_status
    assert_equal 1, cache.writes.size
    assert_equal [:recording_studio_external_embed, :oembed, :youtube, CANONICAL_URL], cache.writes.first[:name]
    assert_equal 12.hours, cache.writes.first[:expires_in]
  end

  def test_a_thumbnail_timeout_tries_the_next_size
    stub_images do |uri|
      raise Timeout::Error, "slow" if uri.path.include?("maxresdefault")

      [200, jpeg(640, 480)]
    end

    embed = resolve_watch

    assert_equal SD_URL, embed.thumbnail_url
    assert_nil embed.description
    assert_nil embed.duration
  end

  def stub_images
    RecordingStudio::ExternalEmbed.configuration.http = lambda do |uri|
      @calls << uri
      next [200, oembed_body.to_json] unless uri.host == "i.ytimg.com"

      yield uri
    end
  end

  def resolve_watch
    RecordingStudio::ExternalEmbed.resolve("https://youtu.be/#{VIDEO_ID}")
  end

  def oembed_body
    {
      "title" => "Song",
      "author_name" => "Rick",
      "author_url" => "https://www.youtube.com/@rick",
      "thumbnail_url" => HQ_URL,
      "width" => 200,
      "height" => 113,
      "html" => "<iframe src=\"https://evil.example/embed\"></iframe>",
      "description" => "lyrics",
      "duration" => 212
    }
  end

  def jpeg(width, height)
    [0xFF, 0xD8, 0xFF, 0xC0, 0x00, 0x0B, 0x08,
     (height >> 8) & 0xFF, height & 0xFF,
     (width >> 8) & 0xFF, width & 0xFF,
     0x01, 0x01, 0x11, 0x00, 0xFF, 0xD9].pack("C*")
  end

  class RememberingCache
    attr_reader :writes

    def initialize
      @values = {}
      @writes = []
    end

    def read(name)
      @values[name]
    end

    def write(name, value, expires_in:)
      @writes << { name: name, expires_in: expires_in }
      @values[name] = value
    end
  end
end

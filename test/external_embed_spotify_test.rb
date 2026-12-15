# frozen_string_literal: true

require "test_helper"
require "json"

class ExternalEmbedSpotifyTest < Minitest::Test
  EPISODE_ID = "4rOoJ6Egrf8K2IrywzwOMk"
  SHOW_ID = "6kAsbP8pxwaU2kPibKTuHE"
  TRACK_ID = "11dFghVXANMlKmJXsNCbNl"
  ALBUM_ID = "4aawyAB9vmqN3uQ7FjRGTy"
  PLAYLIST_ID = "37i9dQZF1DXcBWIGoYBM5M"
  THUMBNAIL = "https://i.scdn.co/image/ab67616d0000b273example"
  KINDS = {
    "episode" => EPISODE_ID,
    "show" => SHOW_ID,
    "track" => TRACK_ID,
    "album" => ALBUM_ID,
    "playlist" => PLAYLIST_ID
  }.freeze

  def setup
    @calls = []
    config = RecordingStudio::ExternalEmbed.configuration
    config.resolver = ->(_host) { ["1.1.1.1"] }
    config.http = lambda do |uri|
      @calls << uri
      [200, payload.to_json]
    end
    config.cache = nil
    config.cache_ttl = 12.hours
  end

  def teardown
    config = RecordingStudio::ExternalEmbed.configuration
    config.http = nil
    config.resolver = nil
    config.cache = nil
    config.cache_ttl = 12.hours
  end

  def test_episode_show_track_album_and_playlist_urls_share_one_embed_shape
    KINDS.each do |kind, id|
      [
        "https://open.spotify.com/#{kind}/#{id}",
        "https://open.spotify.com/#{kind}/#{id}/",
        "http://open.spotify.com/#{kind}/#{id}",
        "HTTPS://OPEN.SPOTIFY.COM/#{kind}/#{id}",
        "https://open.spotify.com./#{kind}/#{id}",
        "https://open.spotify.com/embed/#{kind}/#{id}",
        "https://open.spotify.com/intl-de/#{kind}/#{id}?si=abc&utm_source=copy-link"
      ].each do |url|
        embed = RecordingStudio::ExternalEmbed.resolve(url)

        assert_equal true, embed.supported?, url
        assert_equal :spotify, embed.provider, url
        assert_equal "Spotify", embed.provider_label, url
        assert_equal :audio, embed.content_type, url
        assert_equal id, embed.external_id, url
        assert_equal "https://open.spotify.com/embed/#{kind}/#{id}", embed.embed_url, url
        assert_equal "https://open.spotify.com/#{kind}/#{id}", embed.canonical_url, url
        refute_includes embed.embed_url, "evil.example", url
      end
    end
  end

  def test_oembed_maps_title_and_thumbnail_and_leaves_absent_fields_nil
    embed = resolve_episode

    assert_equal "Morning show", embed.title
    assert_equal THUMBNAIL, embed.thumbnail_url
    assert_nil embed.author_name
    assert_nil embed.author_url
    assert_nil embed.description
    assert_nil embed.duration
    assert_equal :fetched, embed.metadata_status
    assert_equal Rational(4, 1), embed.aspect_ratio
    assert_equal "https://open.spotify.com/embed/episode/#{EPISODE_ID}", embed.embed_url
    query = URI.decode_www_form(@calls.fetch(0).query).to_h
    assert_equal "https://open.spotify.com/episode/#{EPISODE_ID}", query["url"]
    assert_equal "json", query["format"]
    assert_equal "open.spotify.com", @calls.fetch(0).host
    assert_equal 1, @calls.size
  end

  def test_author_name_and_duration_are_copied_only_when_the_response_includes_them
    @payload = payload.merge(
      "author_name" => "Ada",
      "author_url" => "https://open.spotify.com/show/#{SHOW_ID}",
      "duration" => 1_812
    )

    embed = resolve_episode

    assert_equal "Ada", embed.author_name
    assert_equal "https://open.spotify.com/show/#{SHOW_ID}", embed.author_url
    assert_equal 1_812, embed.duration
    assert_nil embed.description
  end

  def test_a_non_integer_duration_stays_nil
    @payload = payload.merge("duration" => "1812", "author_name" => "  ")

    embed = resolve_episode

    assert_nil embed.duration
    assert_nil embed.author_name
  end

  def test_a_thumbnail_on_another_host_stays_nil
    @payload = payload.merge("thumbnail_url" => "https://evil.example/cover.jpg")

    embed = resolve_episode

    assert_equal "Morning show", embed.title
    assert_nil embed.thumbnail_url
    assert_equal :fetched, embed.metadata_status
  end

  def test_thumbnails_are_kept_for_each_spotify_artwork_host
    %w[i.scdn.co image-cdn-ak.spotifycdn.com image-cdn-fa.spotifycdn.com mosaic.scdn.co].each do |host|
      @payload = payload.merge("thumbnail_url" => "https://#{host}/image/cover.jpg")

      embed = resolve_episode

      assert_equal "https://#{host}/image/cover.jpg", embed.thumbnail_url, host
    end
  end

  def test_missing_dimensions_keep_the_clause_aspect_ratio
    @payload = payload.dup
    @payload.delete("width")
    @payload.delete("height")

    embed = resolve_episode

    assert_equal Rational(3, 1), embed.aspect_ratio
  end

  def test_private_addresses_skip_the_request
    RecordingStudio::ExternalEmbed.configuration.resolver = ->(_host) { ["127.0.0.1"] }
    RecordingStudio::ExternalEmbed.configuration.http = lambda do |_uri|
      flunk "private addresses must not be fetched"
    end

    embed = resolve_episode

    assert_equal "https://open.spotify.com/embed/episode/#{EPISODE_ID}", embed.embed_url
    assert_nil embed.title
    assert_nil embed.duration
    assert_equal :failed, embed.metadata_status
  end

  def test_a_fetched_lookup_is_cached_for_twelve_hours
    cache = RememberingCache.new
    RecordingStudio::ExternalEmbed.configuration.cache = cache
    canonical = "https://open.spotify.com/episode/#{EPISODE_ID}"

    first = resolve_episode
    RecordingStudio::ExternalEmbed.configuration.http = ->(_uri) { flunk "cached lookup must not fetch" }
    second = resolve_episode

    assert_equal THUMBNAIL, first.thumbnail_url
    assert_equal THUMBNAIL, second.thumbnail_url
    assert_nil second.author_name
    assert_nil second.duration
    assert_equal :fetched, second.metadata_status
    assert_equal 1, cache.writes.size
    assert_equal [:recording_studio_external_embed, :oembed, :spotify, canonical], cache.writes.first[:name]
    assert_equal 12.hours, cache.writes.first[:expires_in]
  end

  def test_lookalike_hosts_are_unsupported
    [
      "https://open.spotify.com.evil.example/episode/#{EPISODE_ID}",
      "https://spotify.com/episode/#{EPISODE_ID}",
      "https://play.spotify.com/episode/#{EPISODE_ID}"
    ].each do |url|
      result = RecordingStudio::ExternalEmbed.resolve(url)

      assert_equal false, result.supported?, url
      assert_equal :unsupported, result.reason, url
      refute_respond_to result, :embed_url
    end

    assert_empty @calls
  end

  def test_malformed_spotify_urls_do_not_build_an_embed_url
    [
      "https://open.spotify.com/episode/short",
      "https://open.spotify.com/episode/#{EPISODE_ID}x",
      "https://open.spotify.com/artist/#{EPISODE_ID}",
      "https://open.spotify.com/episode/#{EPISODE_ID}/extra"
    ].each do |url|
      result = RecordingStudio::ExternalEmbed.resolve(url)

      assert_equal false, result.supported?, url
      assert_equal :malformed, result.reason, url
      refute_respond_to result, :embed_url
    end

    assert_empty @calls
  end

  def test_an_unknown_lookup_is_rejected
    error = assert_raises(RecordingStudio::ExternalEmbed::DefinitionError) do
      RecordingStudio::ExternalEmbed::Provider.define(:bad_lookup) do
        host "clips.test"
        embed_host "play.clips.test"
        embeds_as "https://play.clips.test/e/{id}"
        canonical "https://clips.test/v/{id}"
        oembed endpoint: "https://oembed.clips.test/oembed", thumbnail_hosts: ["img.clips.test"], lookup: :other
        match content_type: :audio, aspect: Rational(3, 1) do
          path %r{\A/v/(?<id>[a-z0-9]{8})\z}
        end
      end
    end

    assert_equal "lookup is invalid", error.message
  end

  private

  def resolve_episode
    RecordingStudio::ExternalEmbed.resolve("https://open.spotify.com/episode/#{EPISODE_ID}")
  end

  def payload
    @payload ||= {
      "title" => "Morning show",
      "thumbnail_url" => THUMBNAIL,
      "width" => 400,
      "height" => 100,
      "html" => "<iframe src=\"https://evil.example/embed\"></iframe>",
      "description" => "Shownotes",
      "type" => "rich",
      "provider_name" => "Spotify"
    }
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

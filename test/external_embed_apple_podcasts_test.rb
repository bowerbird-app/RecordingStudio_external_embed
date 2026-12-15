# frozen_string_literal: true

require "test_helper"
require "json"

class ExternalEmbedApplePodcastsTest < Minitest::Test
  SHOW_ID = "1200361736"
  EPISODE_ID = "1000678901234"
  EXAMPLE_EPISODE = "1000807408617"
  EXAMPLE_EMBED = "https://embed.podcasts.apple.com/us/podcast/id#{SHOW_ID}?i=#{EXAMPLE_EPISODE}".freeze
  EXAMPLE_URL = "https://podcasts.apple.com/us/podcast/the-daily/id#{SHOW_ID}?i=#{EXAMPLE_EPISODE}".freeze
  SHOW_EMBED = "https://embed.podcasts.apple.com/us/podcast/id#{SHOW_ID}".freeze
  EPISODE_EMBED = "#{SHOW_EMBED}?i=#{EPISODE_ID}".freeze
  ART_600 = "https://is1-ssl.mzstatic.com/image/thumb/Podcasts115/v4/aa/600x600bb.jpg"
  ART_100 = "https://is3-ssl.mzstatic.com/image/thumb/Podcasts115/v4/aa/100x100bb.jpg"

  def setup
    @calls = []
    @body = nil
    config = RecordingStudio::ExternalEmbed.configuration
    config.resolver = ->(_host) { ["1.1.1.1"] }
    config.http = lambda do |uri|
      @calls << uri
      [200, (@body || episode_body).to_json]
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

  def test_show_urls_use_the_show_iframe
    [
      "https://podcasts.apple.com/us/podcast/the-daily/id#{SHOW_ID}",
      "https://podcasts.apple.com/gb/podcast/id#{SHOW_ID}",
      "https://podcasts.apple.com/podcast/id#{SHOW_ID}",
      "https://www.podcasts.apple.com/us/podcast/the-daily/id#{SHOW_ID}/",
      "http://podcasts.apple.com/us/podcast/the-daily/id#{SHOW_ID}?mt=2",
      "HTTPS://PODCASTS.APPLE.COM./us/podcast/id#{SHOW_ID}"
    ].each do |url|
      embed = RecordingStudio::ExternalEmbed.resolve(url)

      assert_equal true, embed.supported?, url
      assert_equal :apple_podcasts, embed.provider, url
      assert_equal "Apple Podcasts", embed.provider_label, url
      assert_equal :audio, embed.content_type, url
      assert_equal SHOW_ID, embed.external_id, url
      assert_equal SHOW_EMBED, embed.embed_url, url
      assert_equal "https://podcasts.apple.com/podcast/id#{SHOW_ID}", embed.canonical_url, url
    end
  end

  def test_episode_urls_keep_the_episode_id_on_the_iframe
    [
      "https://podcasts.apple.com/us/podcast/episode-name/id#{SHOW_ID}?i=#{EPISODE_ID}",
      "https://podcasts.apple.com/gb/podcast/id#{SHOW_ID}?i=#{EPISODE_ID}&uo=4",
      "https://www.podcasts.apple.com/us/podcast/the-daily/id#{SHOW_ID}?mt=2&i=#{EPISODE_ID}",
      "http://podcasts.apple.com/podcast/id#{SHOW_ID}?i=#{EPISODE_ID}"
    ].each do |url|
      embed = RecordingStudio::ExternalEmbed.resolve(url)

      assert_equal EPISODE_EMBED, embed.embed_url, url
      assert_equal "https://podcasts.apple.com/podcast/id#{SHOW_ID}?i=#{EPISODE_ID}", embed.canonical_url, url
      assert_equal SHOW_ID, embed.external_id, url
      refute_includes embed.embed_url, "evil.example", url
    end
  end

  def test_an_episode_maps_title_author_thumbnail_and_duration
    embed = resolve_episode

    assert_equal "The interview", embed.title
    assert_equal "The Daily", embed.author_name
    refute_equal "Not the show", embed.author_name
    assert_equal ART_600, embed.thumbnail_url
    assert_equal 1_801, embed.duration
    assert_nil embed.description
    assert_nil embed.author_url
    assert_equal :fetched, embed.metadata_status
    assert_equal Rational(660, 175), embed.aspect_ratio
    assert_equal EPISODE_EMBED, embed.embed_url
    query = URI.decode_www_form(@calls.fetch(0).query).to_h
    assert_equal({ "id" => EPISODE_ID }, query)
    assert_equal "itunes.apple.com", @calls.fetch(0).host
    assert_equal "/lookup", @calls.fetch(0).path
    assert_equal 1, @calls.size
  end

  def test_a_show_leaves_duration_nil
    @body = show_body
    row = @body.fetch("results").find { |item| item["collectionType"] == "Podcast" }
    row["trackTimeMillis"] = 1_801_500
    row["trackName"] = "Not the show"
    row["artistName"] = "The New York Times"

    embed = resolve_show

    assert_equal "The Daily", embed.title
    assert_equal "The New York Times", embed.author_name
    assert_equal ART_600, embed.thumbnail_url
    assert_nil embed.duration
    assert_nil embed.description
    assert_nil embed.author_url
    assert_equal SHOW_EMBED, embed.embed_url
    query = URI.decode_www_form(@calls.fetch(0).query).to_h
    assert_equal SHOW_ID, query["id"]
    refute query.key?("url")
    refute query.key?("format")
    assert_equal 1, @calls.size
  end

  def test_absent_fields_stay_nil
    @body = {
      "resultCount" => 1,
      "results" => [
        {
          "kind" => "podcast-episode",
          "trackId" => EPISODE_ID.to_i,
          "collectionId" => SHOW_ID.to_i,
          "trackName" => "The interview",
          "artistName" => "Not the show",
          "description" => "Shownotes",
          "artistViewUrl" => "https://podcasts.apple.com/us/podcast/id#{SHOW_ID}",
          "trackTimeMillis" => 500,
          "artworkUrl30" => "http://is1-ssl.mzstatic.com/insecure.jpg"
        }
      ]
    }

    embed = resolve_episode

    assert_equal "The interview", embed.title
    assert_nil embed.author_name
    assert_nil embed.thumbnail_url
    assert_nil embed.duration
    assert_nil embed.description
    assert_nil embed.author_url
    assert_equal :fetched, embed.metadata_status
  end

  def test_the_largest_allowed_artwork_is_kept_when_600_is_missing
    @body = episode_body
    row = episode_row
    row.delete("artworkUrl600")
    row["artworkUrl100"] = ART_100
    row["artworkUrl60"] = "https://is2-ssl.mzstatic.com/image/thumb/60.jpg"

    embed = resolve_episode

    assert_equal ART_100, embed.thumbnail_url
  end

  def test_an_artwork_host_outside_the_allowlist_is_skipped
    @body = episode_body
    row = episode_row
    row["artworkUrl600"] = "https://evil.example/600.jpg"
    row["artworkUrl100"] = ART_100

    embed = resolve_episode

    assert_equal ART_100, embed.thumbnail_url
  end

  def test_a_song_result_does_not_invent_a_duration
    @body = episode_body
    episode_row["kind"] = "song"

    embed = resolve_episode

    assert_nil embed.duration
    assert_equal "The Daily", embed.title
  end

  def test_an_empty_lookup_leaves_the_fields_nil
    @body = empty_lookup

    embed = resolve_episode

    assert_equal EPISODE_EMBED, embed.embed_url
    assert_nil embed.title
    assert_nil embed.author_name
    assert_nil embed.thumbnail_url
    assert_nil embed.duration
    assert_equal :none, embed.metadata_status
    assert_equal 2, @calls.size
    assert_equal({ "id" => SHOW_ID, "entity" => "podcastEpisode", "limit" => "200" }, query_of(1))
  end

  def test_an_empty_episode_lookup_uses_the_matching_show_episode
    script_http(empty_lookup, list_with_example)

    embed = resolve_example

    assert_equal EXAMPLE_EMBED, embed.embed_url
    assert_equal "How a Tiny Chip Became America's Biggest Weapon", embed.title
    assert_equal "The Daily", embed.author_name
    assert_equal ART_600, embed.thumbnail_url
    assert_equal 2_061, embed.duration
    assert_nil embed.description
    assert_nil embed.author_url
    assert_equal :fetched, embed.metadata_status
    assert_equal({ "id" => EXAMPLE_EPISODE }, query_of(0))
    assert_equal({ "id" => SHOW_ID, "entity" => "podcastEpisode", "limit" => "200" }, query_of(1))
    assert_equal "itunes.apple.com", @calls.fetch(1).host
    assert_equal "/lookup", @calls.fetch(1).path
    assert_equal 2, @calls.size
  end

  def test_a_show_list_episode_without_a_show_name_leaves_the_author_nil
    body = list_with_example
    episode = body.fetch("results").find { |row| row["kind"] == "podcast-episode" }
    episode.delete("collectionName")
    episode["artistName"] = "Not the show"
    script_http(empty_lookup, body)

    embed = resolve_example

    assert_equal "How a Tiny Chip Became America's Biggest Weapon", embed.title
    assert_nil embed.author_name
    assert_equal 2, @calls.size
  end

  def test_a_show_episode_list_larger_than_the_default_cap_is_read
    body = list_with_example
    body.fetch("results").last["description"] = "n" * 70_000
    assert_operator body.to_json.bytesize, :>, 65_536
    script_http(empty_lookup, body)

    embed = resolve_example

    assert_equal "How a Tiny Chip Became America's Biggest Weapon", embed.title
    assert_equal "The Daily", embed.author_name
    assert_equal ART_600, embed.thumbnail_url
    assert_equal 2_061, embed.duration
  end

  def test_a_show_episode_list_above_the_read_cap_is_not_guessed
    body = list_with_example
    body.fetch("results").last["description"] = "n" * (2 * 1024 * 1024)
    assert_operator body.to_json.bytesize, :>, 2 * 1024 * 1024
    script_http(empty_lookup, body)

    embed = resolve_example

    assert_nil embed.title
    assert_nil embed.author_name
    assert_nil embed.thumbnail_url
    assert_nil embed.duration
    assert_equal :failed, embed.metadata_status
    assert_equal 2, @calls.size
  end

  def test_a_missing_track_falls_back_to_the_show
    script_http(empty_lookup, list_without_example)

    embed = resolve_example

    assert_equal "The Daily", embed.title
    assert_equal "The New York Times", embed.author_name
    assert_equal ART_600, embed.thumbnail_url
    assert_nil embed.duration
    assert_nil embed.description
    assert_equal :fetched, embed.metadata_status
    assert_equal 2, @calls.size
  end

  def test_empty_episode_and_show_lookups_leave_the_fields_nil
    script_http(empty_lookup, empty_lookup)

    embed = resolve_example

    assert_equal EXAMPLE_EMBED, embed.embed_url
    assert_nil embed.title
    assert_nil embed.author_name
    assert_nil embed.thumbnail_url
    assert_nil embed.duration
    assert_equal :none, embed.metadata_status
    assert_equal({ "id" => EXAMPLE_EPISODE }, query_of(0))
    assert_equal({ "id" => SHOW_ID, "entity" => "podcastEpisode", "limit" => "200" }, query_of(1))
  end

  def test_an_empty_show_lookup_does_not_request_episodes
    @body = empty_lookup

    embed = resolve_show

    assert_equal 1, @calls.size
    refute_includes @calls.fetch(0).query, "entity"
    assert_nil embed.title
    assert_equal :none, embed.metadata_status
  end

  def test_a_private_address_on_the_show_list_skips_that_request
    answers = [["1.1.1.1"], ["10.0.0.8"]]
    RecordingStudio::ExternalEmbed.configuration.resolver = ->(_host) { answers.shift || ["10.0.0.8"] }
    script_http(empty_lookup, list_with_example)

    embed = resolve_example

    assert_equal 1, @calls.size
    assert_nil embed.title
    assert_nil embed.duration
    assert_equal :failed, embed.metadata_status
  end

  def test_a_recovered_episode_is_cached_for_twelve_hours
    cache = RememberingCache.new
    RecordingStudio::ExternalEmbed.configuration.cache = cache
    script_http(empty_lookup, list_with_example)
    canonical = "https://podcasts.apple.com/podcast/id#{SHOW_ID}?i=#{EXAMPLE_EPISODE}"

    first = resolve_example
    RecordingStudio::ExternalEmbed.configuration.http = ->(_uri) { flunk "cached lookup must not fetch" }
    second = resolve_example

    assert_equal 2_061, first.duration
    assert_equal "The Daily", second.author_name
    assert_equal ART_600, second.thumbnail_url
    assert_equal :fetched, second.metadata_status
    assert_equal 1, cache.writes.size
    assert_equal [:recording_studio_external_embed, :oembed, :apple_podcasts, canonical], cache.writes.first[:name]
    assert_equal 12.hours, cache.writes.first[:expires_in]
  end

  def test_an_episode_list_limit_above_the_itunes_maximum_is_rejected
    error = assert_raises(RecordingStudio::ExternalEmbed::DefinitionError) do
      RecordingStudio::ExternalEmbed::Provider.define(:too_many_episodes) do
        host "casts.test"
        embeds_as "https://casts.test/embed/{id}"
        canonical "https://casts.test/watch/{id}"
        oembed endpoint: "https://itunes.apple.com/lookup",
               thumbnail_hosts: ["is1-ssl.mzstatic.com"],
               lookup: :itunes,
               episode_entity: "podcastEpisode",
               episode_limit: 201
        match(content_type: :audio, aspect: Rational(1, 1)) { path %r{\A/id(?<id>[0-9]+)\z} }
      end
    end

    assert_equal "episode list is invalid", error.message
  end

  def test_private_addresses_skip_the_request
    RecordingStudio::ExternalEmbed.configuration.resolver = ->(_host) { ["10.0.0.8"] }
    RecordingStudio::ExternalEmbed.configuration.http = lambda do |_uri|
      flunk "private addresses must not be fetched"
    end

    embed = resolve_episode

    assert_equal EPISODE_EMBED, embed.embed_url
    assert_nil embed.title
    assert_nil embed.duration
    assert_equal :failed, embed.metadata_status
  end

  def test_a_fetched_lookup_is_cached_for_twelve_hours
    cache = RememberingCache.new
    RecordingStudio::ExternalEmbed.configuration.cache = cache
    canonical = "https://podcasts.apple.com/podcast/id#{SHOW_ID}?i=#{EPISODE_ID}"

    first = resolve_episode
    RecordingStudio::ExternalEmbed.configuration.http = ->(_uri) { flunk "cached lookup must not fetch" }
    second = resolve_episode

    assert_equal 1_801, first.duration
    assert_equal 1_801, second.duration
    assert_equal ART_600, second.thumbnail_url
    assert_equal :fetched, second.metadata_status
    assert_equal 1, cache.writes.size
    assert_equal [:recording_studio_external_embed, :oembed, :apple_podcasts, canonical], cache.writes.first[:name]
    assert_equal 12.hours, cache.writes.first[:expires_in]
  end

  def test_lookalike_hosts_are_unsupported
    [
      "https://podcasts.apple.com.evil.example/us/podcast/id#{SHOW_ID}",
      "https://embed.podcasts.apple.com/us/podcast/id#{SHOW_ID}",
      "https://itunes.apple.com/lookup?id=#{SHOW_ID}"
    ].each do |url|
      result = RecordingStudio::ExternalEmbed.resolve(url)

      assert_equal false, result.supported?, url
      assert_equal :unsupported, result.reason, url
      refute_respond_to result, :embed_url
    end

    assert_empty @calls
  end

  def test_malformed_apple_urls_do_not_build_an_embed_url
    [
      "https://podcasts.apple.com/us/podcast/the-daily",
      "https://podcasts.apple.com/us/podcast/id",
      "https://podcasts.apple.com/us/browse",
      "https://podcasts.apple.com/us/podcast/id#{SHOW_ID}?i=abc",
      "https://podcasts.apple.com/us/podcast/the-daily/extra/id#{SHOW_ID}"
    ].each do |url|
      result = RecordingStudio::ExternalEmbed.resolve(url)

      assert_equal false, result.supported?, url
      assert_equal :malformed, result.reason, url
      refute_respond_to result, :embed_url
    end

    assert_empty @calls
  end

  private

  def episode_row
    @body.fetch("results").find { |row| row["trackId"] == EPISODE_ID.to_i }
  end

  def resolve_episode
    RecordingStudio::ExternalEmbed.resolve(
      "https://podcasts.apple.com/us/podcast/the-interview/id#{SHOW_ID}?i=#{EPISODE_ID}"
    )
  end

  def resolve_show
    RecordingStudio::ExternalEmbed.resolve("https://podcasts.apple.com/us/podcast/the-daily/id#{SHOW_ID}")
  end

  def resolve_example
    RecordingStudio::ExternalEmbed.resolve(EXAMPLE_URL)
  end

  def query_of(index)
    URI.decode_www_form(@calls.fetch(index).query).to_h
  end

  def script_http(*bodies)
    queue = bodies.flatten
    RecordingStudio::ExternalEmbed.configuration.http = lambda do |uri|
      @calls << uri
      [200, (queue.shift || empty_lookup).to_json]
    end
  end

  def empty_lookup
    { "resultCount" => 0, "results" => [] }
  end

  def list_with_example
    {
      "resultCount" => 2,
      "results" => [
        show_wrapper("Show only"),
        example_episode
      ]
    }
  end

  def list_without_example
    {
      "resultCount" => 2,
      "results" => [
        show_wrapper("The New York Times"),
        {
          "kind" => "podcast-episode",
          "trackId" => EPISODE_ID.to_i,
          "trackName" => "Some other episode",
          "artistName" => "Someone else",
          "artworkUrl600" => ART_100,
          "trackTimeMillis" => 50_000
        }
      ]
    }
  end

  def show_wrapper(author)
    {
      "wrapperType" => "track",
      "kind" => "podcast",
      "trackId" => SHOW_ID.to_i,
      "collectionId" => SHOW_ID.to_i,
      "collectionName" => "The Daily",
      "trackName" => "The Daily",
      "artistName" => author,
      "artworkUrl600" => ART_600,
      "trackTimeMillis" => 2_061
    }
  end

  def example_episode
    {
      "wrapperType" => "podcastEpisode",
      "kind" => "podcast-episode",
      "trackId" => EXAMPLE_EPISODE.to_i,
      "collectionId" => SHOW_ID.to_i,
      "trackName" => "How a Tiny Chip Became America's Biggest Weapon",
      "collectionName" => "The Daily",
      "artistName" => "The New York Times",
      "artworkUrl600" => ART_600,
      "artworkUrl100" => ART_100,
      "trackTimeMillis" => 2_061_000,
      "description" => "Shownotes stay off the embed",
      "artistViewUrl" => "https://podcasts.apple.com/us/podcast/id#{SHOW_ID}"
    }
  end

  def episode_body
    {
      "resultCount" => 1,
      "results" => [
        {
          "wrapperType" => "collection",
          "collectionId" => SHOW_ID.to_i,
          "collectionName" => "The Daily",
          "artistName" => "The Daily"
        },
        {
          "wrapperType" => "track",
          "kind" => "podcast-episode",
          "trackId" => EPISODE_ID.to_i,
          "collectionId" => SHOW_ID.to_i,
          "trackName" => "The interview",
          "collectionName" => "The Daily",
          "artistName" => "Not the show",
          "artworkUrl600" => ART_600,
          "artworkUrl100" => ART_100,
          "trackTimeMillis" => 1_801_500,
          "description" => "Shownotes that stay off the embed",
          "artistViewUrl" => "https://podcasts.apple.com/us/podcast/id#{SHOW_ID}"
        }
      ]
    }
  end

  def show_body
    {
      "resultCount" => 1,
      "results" => [
        {
          "wrapperType" => "track",
          "kind" => "podcast-episode",
          "trackId" => 100_000_000_001,
          "collectionId" => SHOW_ID.to_i,
          "trackName" => "Some other episode",
          "artistName" => "Someone else",
          "trackTimeMillis" => 999_000
        },
        {
          "wrapperType" => "collection",
          "collectionType" => "Podcast",
          "collectionId" => SHOW_ID.to_i,
          "collectionName" => "The Daily",
          "artistName" => "The Daily",
          "artworkUrl600" => ART_600,
          "description" => "A daily news podcast"
        }
      ]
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

# frozen_string_literal: true

require "test_helper"

class DummyExternalEmbedProvidersTest < ActiveSupport::TestCase
  test "catalog includes built-in and dummy providers" do
    keys = RecordingStudio::ExternalEmbed.send(:providers).map(&:key)

    assert_includes keys, :youtube
    assert_includes keys, :vimeo
    assert_includes keys, :spotify
    assert_includes keys, :apple_podcasts
    assert_includes keys, :loom
    assert_includes keys, :wistia
    assert_includes keys, :twitch
    assert_includes keys, :twitch_clip
  end

  test "dummy sample spotify and apple urls resolve to embed iframes" do
    episode = RecordingStudio::ExternalEmbed.resolve("https://open.spotify.com/episode/4rOoJ6Egrf8K2IrywzwOMk")
    show = RecordingStudio::ExternalEmbed.resolve("https://podcasts.apple.com/us/podcast/the-daily/id1200361736")
    apple_episode = RecordingStudio::ExternalEmbed.resolve(
      "https://podcasts.apple.com/us/podcast/the-daily/id1200361736?i=1000678901234"
    )

    assert episode.supported?
    assert_equal :spotify, episode.provider
    assert_equal "https://open.spotify.com/embed/episode/4rOoJ6Egrf8K2IrywzwOMk", episode.embed_url

    assert show.supported?
    assert_equal :apple_podcasts, show.provider
    assert_equal "https://embed.podcasts.apple.com/us/podcast/id1200361736", show.embed_url
    assert_nil show.duration

    assert_equal :apple_podcasts, apple_episode.provider
    assert_equal "https://embed.podcasts.apple.com/us/podcast/id1200361736?i=1000678901234", apple_episode.embed_url
  end

  test "dummy sample vimeo url resolves to player embed" do
    embed = RecordingStudio::ExternalEmbed.resolve("https://vimeo.com/524933864")

    assert embed.supported?
    assert_equal :vimeo, embed.provider
    assert_equal "https://player.vimeo.com/video/524933864", embed.embed_url
  end

  test "dummy sample wistia watch url resolves via wmediaid to iframe embed" do
    embed = RecordingStudio::ExternalEmbed.resolve(
      "https://wistia.com/watch/video-strategy?wchannelid=7bl63kge0w&wmediaid=x10zt19irk"
    )

    assert embed.supported?
    assert_equal :wistia, embed.provider
    assert_equal "https://fast.wistia.net/embed/iframe/x10zt19irk", embed.embed_url
    assert_equal "https://wistia.com/medias/x10zt19irk", embed.canonical_url
  end

  test "dummy twitch embed urls include parent hosts for iframe embedding" do
    vod = RecordingStudio::ExternalEmbed.resolve("https://m.twitch.tv/videos/2888602700")
    clip = RecordingStudio::ExternalEmbed.resolve(
      "https://m.twitch.tv/caseoh_/clip/SparklyFairRatTBTacoLeft-10mLZLdWr0rj_REX"
    )

    assert_equal :twitch, vod.provider
    assert_equal "https://player.twitch.tv/?video=v2888602700", vod.embed_url.split("&").first
    assert_includes vod.embed_url, "parent=ripeness-unreached-wham.ngrok-free.dev"

    assert_equal :twitch, clip.provider
    assert_includes clip.embed_url, "https://clips.twitch.tv/embed?clip=SparklyFairRatTBTacoLeft-10mLZLdWr0rj_REX"
    assert_includes clip.embed_url, "parent=ripeness-unreached-wham.ngrok-free.dev"
  end
end

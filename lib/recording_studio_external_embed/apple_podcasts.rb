# frozen_string_literal: true

module RecordingStudio
  module ExternalEmbed
    module ApplePodcasts
      ID = /\A[0-9]{1,64}\z/
      PATH = %r{\A/(?:[A-Za-z]{2}/)?podcast/(?:[^/]+/)?id(?<id>[0-9]{1,64})/?\z}
      EMBED = "https://embed.podcasts.apple.com/us/podcast/id{id}"
      EMBED_EPISODE = "https://embed.podcasts.apple.com/us/podcast/id{id}?i={hash}"
      CANONICAL = "https://podcasts.apple.com/podcast/id{id}"
      CANONICAL_EPISODE = "https://podcasts.apple.com/podcast/id{id}?i={hash}"
      THUMBNAIL_HOSTS = %w[
        is1-ssl.mzstatic.com
        is2-ssl.mzstatic.com
        is3-ssl.mzstatic.com
        is4-ssl.mzstatic.com
        is5-ssl.mzstatic.com
      ].freeze
      FRAME = Rational(660, 175)

      def self.build
        Provider.define(:apple_podcasts) { ApplePodcasts.apply(self) }
      end

      def self.apply(builder)
        builder.host "podcasts.apple.com", "www.podcasts.apple.com"
        builder.embed_host "embed.podcasts.apple.com"
        builder.label "Apple Podcasts"
        builder.embeds_as EMBED
        builder.canonical CANONICAL
        declare_lookup(builder)
        builder.match(content_type: :audio, aspect: FRAME) { ApplePodcasts.matches(self) }
      end

      def self.declare_lookup(builder)
        builder.oembed endpoint: "https://itunes.apple.com/lookup",
                       thumbnail_hosts: THUMBNAIL_HOSTS,
                       lookup: :itunes,
                       dimensions: false,
                       episode_entity: "podcastEpisode",
                       episode_limit: Oembed::EpisodeList::LIMIT
      end

      def self.matches(matcher)
        matcher.path PATH,
                     hash_param: "i",
                     hash_pattern: ID,
                     embeds_as: EMBED_EPISODE,
                     canonical: CANONICAL_EPISODE
        matcher.path PATH
      end
    end
  end
end

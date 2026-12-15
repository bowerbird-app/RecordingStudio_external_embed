# frozen_string_literal: true

module RecordingStudio
  module ExternalEmbed
    module Spotify
      ID = "[0-9A-Za-z]{22}"
      HOSTS = %w[open.spotify.com].freeze
      THUMBNAIL_HOSTS = %w[
        i.scdn.co
        image-cdn-ak.spotifycdn.com
        image-cdn-fa.spotifycdn.com
        mosaic.scdn.co
      ].freeze
      KINDS = %w[episode show track album playlist].freeze
      FRAME = Rational(3, 1)

      def self.build
        Provider.define(:spotify) { Spotify.apply(self) }
      end

      def self.apply(builder)
        builder.host(*HOSTS)
        builder.label "Spotify"
        builder.embeds_as embed_template("episode")
        builder.canonical canonical_template("episode")
        builder.oembed endpoint: "https://open.spotify.com/oembed",
                       thumbnail_hosts: THUMBNAIL_HOSTS,
                       duration: true
        builder.match(content_type: :audio, aspect: FRAME) { Spotify.matches(self) }
      end

      def self.matches(matcher)
        KINDS.each { |kind| kind_match(matcher, kind) }
      end

      def self.kind_match(matcher, kind)
        matcher.path path_for(kind), embeds_as: embed_template(kind), canonical: canonical_template(kind)
      end

      def self.path_for(kind)
        %r{\A/(?:intl-[a-z]{2}/)?(?:embed/)?#{kind}/(?<id>#{ID})/?\z}
      end

      def self.embed_template(kind)
        "https://open.spotify.com/embed/#{kind}/{id}"
      end

      def self.canonical_template(kind)
        "https://open.spotify.com/#{kind}/{id}"
      end
    end
  end
end

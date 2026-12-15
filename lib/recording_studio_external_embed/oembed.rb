# frozen_string_literal: true

require "ipaddr"
require "openssl"
require "json"
require "net/http"
require "resolv"
require "uri"

module RecordingStudio
  module ExternalEmbed
    module Oembed
      class Presentation
        attr_reader :title, :description, :author_name, :author_url, :thumbnail_url, :width, :height,
                    :duration, :metadata_status, :checked_thumbnails

        def self.none
          for_status(:none)
        end

        def self.for_status(metadata_status)
          new(metadata_status: metadata_status)
        end

        def initialize(**attrs)
          assign(attrs)
          @checked_thumbnails = attrs.fetch(:checked_thumbnails, false)
          raise ArgumentError, "metadata status is invalid" unless known_status?

          freeze
        end

        def with(thumbnail_url:, checked_thumbnails:)
          self.class.new(
            title: title, description: description, author_name: author_name, author_url: author_url,
            thumbnail_url: thumbnail_url, width: width, height: height, duration: duration,
            metadata_status: metadata_status, checked_thumbnails: checked_thumbnails
          )
        end

        def data?
          named? || thumbnail_url || width || height || duration
        end

        def cacheable?
          metadata_status == :fetched
        end

        private

        def known_status?
          Embed::METADATA_STATUSES.include?(metadata_status)
        end

        def named?
          title || description || author_name || author_url
        end

        def assign(attrs)
          names = %i[title description author_name author_url thumbnail_url width height duration metadata_status]
          names.each { |name| instance_variable_set(:"@#{name}", attrs[name]) }
        end
      end

      class Endpoint
        LOOKUPS = %i[oembed itunes].freeze
        attr_reader :endpoint, :thumbnail_hosts, :width, :thumbnail_candidates, :episode_list

        def self.build(endpoint:, thumbnail_hosts:, **options)
          parsed_endpoint(endpoint)
          hosts = Array(thumbnail_hosts).map { |name| name.to_s.downcase }
          raise DefinitionError, "thumbnail host is invalid" unless hosts.all? { |name| public_name?(name) }

          new(endpoint, hosts.freeze, settings(options, hosts))
        end

        def self.settings(options, hosts)
          {
            width: checked_width(options[:width]),
            description: options[:description],
            duration: options[:duration],
            dimensions: options.fetch(:dimensions, true),
            thumbnail_candidates: checked_candidates(options[:thumbnail_candidates], hosts),
            lookup: checked_lookup(options[:lookup]),
            episode_list: EpisodeList.accept(options[:episode_entity], options[:episode_limit])
          }
        end

        def self.parsed_endpoint(endpoint)
          uri = URI.parse(endpoint.to_s)
          return uri if public_endpoint?(uri)

          raise DefinitionError, "oEmbed endpoint must be a public https origin"
        rescue URI::InvalidURIError
          raise DefinitionError, "oEmbed endpoint must be a public https origin"
        end

        def self.public_endpoint?(uri)
          return false unless uri.is_a?(URI::HTTPS)
          return false if uri.userinfo
          return false unless public_name?(uri.host.to_s.downcase)

          uri.port.nil? || uri.port == 443
        end

        def self.public_name?(host)
          return false unless host.match?(/\A[a-z0-9.-]+\z/)
          return false if host.include?("..") || host.start_with?(".") || host.end_with?(".")

          !ip_literal?(host)
        end

        def self.ip_literal?(host)
          IPAddr.new(host)
          true
        rescue IPAddr::InvalidAddressError
          false
        end

        def self.checked_width(width)
          return nil if width.nil?
          raise DefinitionError, "oEmbed width is invalid" unless width.is_a?(Integer) && width.positive?

          width
        end

        def self.checked_lookup(lookup)
          value = lookup || :oembed
          return value if LOOKUPS.include?(value)

          raise DefinitionError, "lookup is invalid"
        end

        def self.checked_candidates(candidates, hosts)
          Array(candidates).map { |template| checked_candidate(template, hosts) }.freeze
        end

        def self.checked_candidate(template, hosts)
          sample = template.to_s.sub("{id}", "placeholder")
          uri = URI.parse(sample)
          valid = template.is_a?(String) && template.scan("{id}").size == 1 && public_thumbnail?(uri, hosts)
          return template if valid

          raise DefinitionError, "thumbnail candidate is invalid"
        rescue URI::InvalidURIError
          raise DefinitionError, "thumbnail candidate is invalid"
        end

        def self.public_thumbnail?(uri, hosts)
          uri.is_a?(URI::HTTPS) && uri.userinfo.nil? && hosts.include?(uri.host) && (uri.port.nil? || uri.port == 443)
        end

        private_class_method :new, :parsed_endpoint, :public_endpoint?, :public_name?, :ip_literal?,
                             :checked_width, :checked_lookup, :checked_candidates, :checked_candidate, :settings

        def initialize(endpoint, thumbnail_hosts, settings)
          @endpoint = endpoint
          @thumbnail_hosts = thumbnail_hosts
          @width = settings.fetch(:width)
          @description = settings.fetch(:description)
          @duration = settings.fetch(:duration)
          @dimensions = settings.fetch(:dimensions)
          @thumbnail_candidates = settings.fetch(:thumbnail_candidates)
          @lookup = settings.fetch(:lookup)
          @episode_list = settings.fetch(:episode_list)
          freeze
        end

        def itunes?
          @lookup == :itunes
        end

        def description?
          @description
        end

        def duration?
          @duration
        end

        def dimensions?
          @dimensions
        end
      end

      class AddressGuard
        UNSAFE_RANGES = ["0.0.0.0", "::", "100.64.0.0/10", "224.0.0.0/4", "240.0.0.0/4", "ff00::/8"].freeze

        def self.safe_address(addresses)
          list = Array(addresses).map(&:to_s)
          return nil if list.empty? || list.any? { |address| unsafe?(address) }

          list.first
        end

        def self.unsafe?(address)
          ip = coerced_ip(address)
          return true unless ip
          return true if ip.loopback? || ip.private? || ip.link_local?

          unsafe_range?(ip)
        end

        def self.coerced_ip(address)
          ip = IPAddr.new(address)
          return ip.native if ip.respond_to?(:ipv4_mapped?) && ip.ipv4_mapped?

          ip
        rescue IPAddr::Error
          nil
        end

        def self.unsafe_range?(ip)
          UNSAFE_RANGES.any? { |range| IPAddr.new(range).include?(ip) }
        end

        private_class_method :unsafe?, :coerced_ip, :unsafe_range?
      end

      class Query
        def self.uri(endpoint, canonical_url)
          new(endpoint, canonical_url).uri
        end

        def self.itunes_id(canonical_url)
          new(nil, canonical_url).itunes_id
        end

        def self.episode_id(canonical_url)
          new(nil, canonical_url).episode_id
        end

        def self.show_id(canonical_url)
          new(nil, canonical_url).show_id
        end

        def self.episode_list_uri(endpoint, canonical_url)
          new(endpoint, canonical_url).episode_list_uri
        end

        def initialize(endpoint, canonical_url)
          @endpoint = endpoint
          @canonical_url = canonical_url
        end

        def uri
          parsed = URI.parse(@endpoint.endpoint)
          pairs = pairs_for(parsed)
          return nil unless pairs

          parsed.query = URI.encode_www_form(pairs)
          parsed if same_origin?(parsed)
        rescue URI::InvalidURIError
          nil
        end

        def itunes_id
          episode_id || show_id
        end

        def episode_id
          query_value("i")
        end

        def show_id
          parsed = URI.parse(@canonical_url)
          show = parsed.path[%r{/id([A-Za-z0-9_-]{1,64})/?\z}, 1]
          show if id?(show)
        rescue URI::InvalidURIError
          nil
        end

        def episode_list_uri
          list = @endpoint.episode_list
          show = show_id
          return nil unless list && episode_id && show

          with_query([["id", show], ["entity", list.first], ["limit", list.last.to_s]])
        end

        private

        def pairs_for(parsed)
          return itunes_pairs if @endpoint.itunes?

          params = URI.decode_www_form(parsed.query.to_s)
          params << ["url", @canonical_url]
          params << %w[format json]
          params << ["width", @endpoint.width.to_s] if @endpoint.width
          params
        end

        def itunes_pairs
          id = itunes_id
          return nil unless id

          [["id", id]]
        end

        def query_value(name)
          parsed = URI.parse(@canonical_url)
          value = URI.decode_www_form(parsed.query.to_s).to_h[name]
          value if id?(value)
        rescue URI::InvalidURIError
          nil
        end

        def with_query(pairs)
          parsed = URI.parse(@endpoint.endpoint)
          parsed.query = URI.encode_www_form(pairs)
          parsed if same_origin?(parsed)
        rescue URI::InvalidURIError
          nil
        end

        def same_origin?(parsed)
          origin = URI.parse(@endpoint.endpoint)
          parsed.is_a?(URI::HTTPS) && parsed.host == origin.host
        end

        def id?(value)
          value.to_s.match?(Provider::ID_CHARSET)
        end
      end

      class ResponseStatus
        def self.failure(status, body)
          code = status.to_i
          return :transient_failure if code == 429 || (500..599).cover?(code)
          return :failed unless code == 200 && body

          nil
        end
      end

      class EpisodeList
        # iTunes Search API limit is 1 to 200.
        LIMIT = 200
        # A 200-episode list does not fit in max_bytes.
        BYTE_LIMIT = 2_097_152

        def self.accept(entity, limit)
          return nil if entity.nil? && limit.nil?
          raise DefinitionError, "episode list is invalid" unless listed?(entity, limit)

          [entity, limit].freeze
        end

        def self.recover(gateway, presentation, canonical_url)
          new(gateway, presentation, canonical_url).recover
        end

        def initialize(gateway, presentation, canonical_url)
          @gateway = gateway
          @presentation = presentation
          @canonical_url = canonical_url
        end

        def recover
          uri = list_uri
          return @presentation unless uri

          result = @gateway.exchange(uri, BYTE_LIMIT)
          return result if result.is_a?(Presentation)

          choose(result[0], result[1])
        end

        private

        def self.listed?(entity, limit)
          token = entity.is_a?(String) && entity.match?(/\A[A-Za-z]+\z/)
          capped = limit.is_a?(Integer) && (1..200).cover?(limit)
          token && capped
        end
        private_class_method :listed?

        def list_uri
          return nil unless @presentation.metadata_status == :none

          Query.episode_list_uri(@gateway.endpoint, @canonical_url)
        end

        def choose(status, body)
          failure = ResponseStatus.failure(status, body)
          return Presentation.for_status(failure) if failure

          picked(body)
        end

        def picked(body)
          episode = read(body, Query.episode_id(@canonical_url))
          return episode unless episode.metadata_status == :none

          read(body, Query.show_id(@canonical_url))
        end

        def read(body, lookup_id)
          Metadata.read(body, endpoint: @gateway.endpoint, lookup_id: lookup_id, byte_limit: BYTE_LIMIT)
        end
      end

      class Gateway
        attr_reader :endpoint, :external_id

        def self.lookup(endpoint, canonical_url, provider:, external_id: nil)
          new(endpoint, canonical_url, provider, external_id).lookup
        end

        def initialize(endpoint, canonical_url, provider, external_id = nil)
          @endpoint = endpoint
          @canonical_url = canonical_url
          @provider = provider
          @external_id = external_id
        end

        def lookup
          cached = ResponseCache.read(@provider, @canonical_url)
          return cached if cached

          presentation = fetched
          ResponseCache.write(@provider, @canonical_url, presentation) if presentation.cacheable?
          presentation
        rescue JSON::ParserError
          Presentation.for_status(:failed)
        rescue IOError, SystemCallError, Timeout::Error, SocketError, Resolv::ResolvError,
               OpenSSL::SSL::SSLError, Net::ProtocolError
          Presentation.for_status(:transient_failure)
        end

        def read_pinned(uri, address) = (@address = address) && fetch(uri)

        def exchange(uri, byte_limit)
          refusal = pin(uri)
          return refusal if refusal

          fetch(uri, byte_limit)
        end

        def resolve_host(host)
          resolve(host)
        end

        private

        def fetched
          presentation = EpisodeList.recover(self, retrieve, @canonical_url)
          return presentation unless presentation.cacheable?

          ThumbnailProbe.call(self, presentation)
        end

        def retrieve
          uri = request_uri
          return Presentation.for_status(:failed) unless uri

          refusal = pin(uri)
          return refusal if refusal

          status, body = fetch(uri)
          classify(status, body)
        end

        def pin(uri)
          addresses = Array(resolve(uri.host)).map(&:to_s)
          return Presentation.for_status(:transient_failure) if addresses.empty?

          @address = AddressGuard.safe_address(addresses)
          return if @address

          Presentation.for_status(:failed)
        end

        def classify(status, body)
          failure = ResponseStatus.failure(status, body)
          return Presentation.for_status(failure) if failure

          Metadata.read(body, endpoint: @endpoint, lookup_id: lookup_id)
        end

        def lookup_id
          return nil unless @endpoint.itunes?

          Query.itunes_id(@canonical_url)
        end

        def request_uri
          Query.uri(@endpoint, @canonical_url)
        end

        def resolve(host)
          resolver = RecordingStudio::ExternalEmbed.configuration.resolver
          return resolver.call(host) if resolver

          Resolv.getaddresses(host)
        end

        def fetch(uri, byte_limit = nil)
          client = RecordingStudio::ExternalEmbed.configuration.http
          return client.call(uri) if client

          response = pinned_http(uri).start { |http| http.request(Net::HTTP::Get.new(uri)) }
          limited_body(response, byte_limit)
        end

        def pinned_http(uri)
          settings = RecordingStudio::ExternalEmbed.configuration
          http = Net::HTTP.new(uri.host, uri.port)
          http.ipaddr = @address
          http.use_ssl = true
          http.open_timeout = settings.open_timeout
          http.read_timeout = settings.read_timeout
          http.max_retries = 0
          http
        end

        def limited_body(response, byte_limit = nil)
          body = response.body.to_s
          limit = byte_limit || RecordingStudio::ExternalEmbed.configuration.max_bytes
          return [response.code.to_i, nil] if body.bytesize > limit

          [response.code.to_i, body]
        end
      end

      class Metadata
        DESCRIPTION_LIMIT = 5_000

        def self.read(body, endpoint:, lookup_id: nil, byte_limit: nil)
          new(body, endpoint, lookup_id, byte_limit).read
        end

        def initialize(body, endpoint, lookup_id = nil, byte_limit = nil)
          @body = body
          @endpoint = endpoint
          @lookup_id = lookup_id
          @byte_limit = byte_limit
        end

        def read
          data = parsed_hash
          return Presentation.for_status(:failed) unless data
          return Catalog.read(data, endpoint: @endpoint, lookup_id: @lookup_id) if @endpoint.itunes?

          data.delete("html")
          present(data)
        end

        private

        def present(data)
          presentation = Presentation.new(**attributes(data), metadata_status: :fetched)
          presentation.data? ? presentation : Presentation.none
        end

        def attributes(data)
          {
            title: Fields.clean_text(data["title"]),
            description: described(data),
            author_name: Fields.clean_text(data["author_name"]),
            author_url: Fields.https_url(data["author_url"]),
            thumbnail_url: Fields.https_url(data["thumbnail_url"], hosts: @endpoint.thumbnail_hosts),
            width: dimension(data["width"]),
            height: dimension(data["height"]),
            duration: seconds(data["duration"])
          }
        end

        def described(data)
          return nil unless @endpoint.description?

          Fields.clean_text(data["description"], limit: DESCRIPTION_LIMIT)
        end

        def dimension(value)
          return nil unless @endpoint.dimensions?

          counted(value)
        end

        def seconds(value)
          return nil unless @endpoint.duration?

          counted(value)
        end

        def counted(value)
          value if value.is_a?(Integer) && value.positive?
        end

        def parsed_hash
          return nil if @body.to_s.bytesize > byte_cap

          data = JSON.parse(@body.to_s)
          data if data.is_a?(Hash)
        rescue JSON::ParserError
          nil
        end

        def byte_cap
          @byte_limit || RecordingStudio::ExternalEmbed.configuration.max_bytes
        end
      end

      module Fields
        module_function

        def clean_text(value, limit: 300)
          return nil unless value.is_a?(String)

          text = value.gsub(/[[:cntrl:]<>]/, "").strip
          return nil if text.empty?

          text.length > limit ? text[0, limit] : text
        end

        def https_url(value, hosts: nil)
          uri = URI.parse(value.to_s)
          return nil unless uri.is_a?(URI::HTTPS) && uri.host && uri.userinfo.nil?
          return nil if hosts && !hosts.include?(uri.host.downcase)

          uri.to_s
        rescue URI::InvalidURIError
          nil
        end
      end

      class Catalog
        ARTWORK_KEYS = %w[artworkUrl600 artworkUrl160 artworkUrl100 artworkUrl60 artworkUrl30].freeze

        def self.read(data, endpoint:, lookup_id:)
          new(data, endpoint, lookup_id).read
        end

        def initialize(data, endpoint, lookup_id)
          @data = data
          @endpoint = endpoint
          @lookup_id = lookup_id.to_s
        end

        def read
          row = selected
          return Presentation.none unless row

          presentation = Presentation.new(**attributes(row), metadata_status: :fetched)
          presentation.data? ? presentation : Presentation.none
        end

        private

        def selected
          return nil if @lookup_id.empty?

          results = @data["results"]
          return nil unless results.is_a?(Array)

          rows = results.select { |row| row.is_a?(Hash) }
          rows.find { |row| row["trackId"].to_s == @lookup_id } || collection_row(rows)
        end

        def collection_row(rows)
          rows.find { |row| row["collectionId"].to_s == @lookup_id && !row.key?("trackId") }
        end

        def attributes(row)
          episode = row["kind"] == "podcast-episode"
          {
            title: title(row, episode),
            author_name: author_name(row, episode),
            thumbnail_url: artwork(row),
            duration: episode ? seconds(row["trackTimeMillis"]) : nil
          }
        end

        def author_name(row, episode)
          Fields.clean_text(episode ? row["collectionName"] : row["artistName"])
        end

        def title(row, episode)
          names = episode ? %w[trackName collectionName] : %w[collectionName trackName]
          names.each do |name|
            text = Fields.clean_text(row[name])
            return text if text
          end
          nil
        end

        def seconds(value)
          return nil unless value.is_a?(Integer) && value >= 1_000

          value / 1_000
        end

        def artwork(row)
          artwork_keys(row).each do |key|
            url = Fields.https_url(row[key], hosts: @endpoint.thumbnail_hosts)
            return url if url
          end
          nil
        end

        def artwork_keys(row)
          extras = row.keys.grep(/\AartworkUrl\d+\z/)
          (ARTWORK_KEYS + extras).uniq.sort_by { |key| -key[/\d+/].to_i }
        end
      end

      class Jpeg
        SOF = [0xC0, 0xC1, 0xC2].freeze

        def self.size(body)
          bytes = body.to_s.b
          return nil unless bytes.bytesize > 8 && bytes.getbyte(0) == 0xFF && bytes.getbyte(1) == 0xD8

          read_frames(bytes, 2)
        end

        def self.read_frames(bytes, offset)
          return nil unless frame?(bytes, offset)

          code = bytes.getbyte(offset + 1)
          offset += 2
          return read_frames(bytes, offset) if bare_marker?(code)

          length = (bytes.getbyte(offset) << 8) | bytes.getbyte(offset + 1)
          return nil unless usable_length?(bytes, offset, length)
          return measure(bytes, offset) if SOF.include?(code)

          read_frames(bytes, offset + length)
        end

        def self.frame?(bytes, offset)
          offset + 8 < bytes.bytesize && bytes.getbyte(offset) == 0xFF
        end

        def self.bare_marker?(code)
          code == 0x01 || code == 0xD8 || code.between?(0xD0, 0xD7)
        end

        def self.usable_length?(bytes, offset, length)
          length >= 2 && offset + length <= bytes.bytesize
        end

        def self.measure(bytes, offset)
          height = (bytes.getbyte(offset + 3) << 8) | bytes.getbyte(offset + 4)
          width = (bytes.getbyte(offset + 5) << 8) | bytes.getbyte(offset + 6)
          [width, height]
        end
        private_class_method :read_frames, :frame?, :bare_marker?, :usable_length?, :measure
      end

      class ThumbnailProbe
        PLACEHOLDER = [120, 90].freeze

        def self.call(gateway, presentation)
          new(gateway).call(presentation)
        end

        def initialize(gateway)
          @gateway = gateway
        end

        def call(presentation)
          @urls = poster_urls
          return presentation if @urls.empty?

          chosen, answers = check
          return presentation.with(thumbnail_url: chosen, checked_thumbnails: true) if chosen
          return presentation.with(thumbnail_url: nil, checked_thumbnails: true) if answers == @urls.size

          presentation
        end

        private

        def poster_urls
          id = @gateway.external_id
          return [] unless id.to_s.match?(Provider::ID_CHARSET)

          @gateway.endpoint.thumbnail_candidates.map { |template| template.sub("{id}", id) }
        end

        def check
          answers = 0
          @urls.each do |url|
            status, body = read(url)
            next if status.nil?

            answers += 1
            return [url, answers] if real_image?(status, body)
          end
          [nil, answers]
        end

        def read(url)
          uri = URI.parse(url)
          return nil unless Endpoint.public_thumbnail?(uri, @gateway.endpoint.thumbnail_hosts)

          addresses = Array(@gateway.resolve_host(uri.host)).map(&:to_s)
          return nil if addresses.empty?

          address = AddressGuard.safe_address(addresses)
          return nil unless address

          @gateway.read_pinned(uri, address)
        rescue IOError, SystemCallError, Timeout::Error, SocketError, Resolv::ResolvError,
               OpenSSL::SSL::SSLError, Net::ProtocolError, URI::InvalidURIError
          nil
        end

        def real_image?(status, body)
          return false unless status.to_i == 200
          return true if body.nil?

          size = Jpeg.size(body)
          size && size != PLACEHOLDER
        end
      end

      class ResponseCache
        def self.read(provider, canonical_url)
          new(provider, canonical_url).read
        end

        def self.write(provider, canonical_url, presentation)
          new(provider, canonical_url).write(presentation)
        end

        def initialize(provider, canonical_url)
          @key = [:recording_studio_external_embed, :oembed, provider, canonical_url]
        end

        def read
          store = cache_store
          return nil unless store

          value = store.read(@key)
          value if value.is_a?(Presentation) && value.cacheable?
        rescue StandardError
          nil
        end

        def write(presentation)
          store = cache_store
          return unless store

          store.write(@key, presentation, expires_in: configuration.cache_ttl)
        rescue StandardError
          nil
        end

        private

        def cache_store
          return configuration.cache if configuration.cache
          return unless defined?(Rails) && Rails.respond_to?(:application) && Rails.application

          Rails.cache
        end

        def configuration
          RecordingStudio::ExternalEmbed.configuration
        end
      end
    end
    private_constant :Oembed
  end
end

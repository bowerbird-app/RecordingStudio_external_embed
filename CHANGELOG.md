# Changelog

## 0.10.0

- Pin development and dummy Recording Studio to `v7.17.0` (`~> 7.17`) and Flatpack to `v0.5.42` (`~> 0.5`).
- Move dummy Accessible to `v0.70.0` (`~> 0.70`), Trashable to `v1.3.4` (`~> 1.3`), Cache to `v0.10.0` (`~> 0.10`), Root Switchable to `v0.22.1` (`~> 0.22`), and Metrics to `v0.11.1` (`~> 0.11`). These are development and dummy test dependencies. The gemspec still requires `recording_studio` `>= 7.0`, `< 8.0`. Runtime host requirements do not change.
- Security: lockfile-only dependency updates (action_text-trix 2.1.21, bcrypt 3.1.22, bootsnap 1.27.1, crass 1.0.10, devise 5.0.4, kamal 2.13.0, nokogiri 1.20.0, rdoc 8.2.0, simplecov 1.3.3).
- Compare [v0.9.2...v0.10.0](https://github.com/bowerbird-app/RecordingStudio_external_embed/compare/v0.9.2...v0.10.0).

## 0.9.2

- Apple Podcasts episode `author_name` is the show name, `collectionName` on the episode row. This applies to a direct episode lookup and to the show episode list used when that lookup is empty. `author_name` stays nil when `collectionName` is absent. Show URLs still use `artistName`.
- Spotify `thumbnail_url` is kept for `i.scdn.co`, `image-cdn-ak.spotifycdn.com`, `image-cdn-fa.spotifycdn.com`, and `mosaic.scdn.co`. Those are the hosts the public oEmbed endpoint returns. A thumbnail on any other host stays nil.
- Compare [v0.9.1...v0.9.2](https://github.com/bowerbird-app/RecordingStudio_external_embed/compare/v0.9.1...v0.9.2).

## 0.9.1

- Apple Podcasts episode URLs whose `https://itunes.apple.com/lookup?id=EPISODE` result is empty now look up that show with `id=SHOW&entity=podcastEpisode&limit=200`. 200 is the iTunes maximum. The row whose `trackId` equals the episode id fills `title`, `author_name`, `thumbnail_url`, and `duration` with the same rules as a direct episode lookup. `author_name` stays nil when that row has no `artistName`.
- When that `trackId` is not in the list, the show row supplies title, author, and artwork, and `duration` stays nil. When the show row is missing too, the fields stay nil.
- The extra request uses the address guard. A fetched result is cached for 12 hours on the provider and canonical URL, so the extra lookup is not repeated. That one response may be read up to 2 MiB, because a show episode list does not fit in `max_bytes`. Other lookups stay at `max_bytes`.
- Compare [v0.9.0...v0.9.1](https://github.com/bowerbird-app/RecordingStudio_external_embed/compare/v0.9.0...v0.9.1).

## 0.9.0

- Spotify resolves episode, show, track, album, and playlist URLs on `open.spotify.com`, including `/embed/` and `/intl-xx/` prefixes. Metadata comes from `https://open.spotify.com/oembed` with no API key. `title` and `thumbnail_url` (`i.scdn.co`) are copied. The iframe is `https://open.spotify.com/embed/{kind}/{id}`. `author_name` and `duration` are copied only when that JSON includes them. The public oEmbed response does not include them, so they stay nil. `description` stays nil.
- Apple Podcasts resolves `podcasts.apple.com` show and episode URLs (`?i=` is the episode). Metadata comes from `https://itunes.apple.com/lookup?id=...` with no API key. Episodes fill `title` (`trackName`), `author_name` (`artistName`), `thumbnail_url` (`artworkUrl600` or the largest allowlisted artwork), and `duration` (`trackTimeMillis / 1000` whole seconds). Shows fill title (`collectionName`), author, and thumbnail, and leave `duration` nil. The iframe is `https://embed.podcasts.apple.com/us/podcast/id{show}`.
- Both lookups use the existing address guard and the 12 hour cache. A field stays nil when the response does not supply it.
- Compare [v0.8.0...v0.9.0](https://github.com/bowerbird-app/RecordingStudio_external_embed/compare/v0.8.0...v0.9.0).

## 0.8.0

- Vimeo oEmbed now copies `description` and `duration` (whole seconds) and requests `width=1920`, so `thumbnail_url` is a high-resolution image on `i.vimeocdn.com`.
- YouTube resolve uses the public oEmbed endpoint for the title and author. It does not call the YouTube Data API. `description` and `duration` stay nil. oEmbed width and height are not applied, so Shorts stay 9 by 16.
- YouTube picks `thumbnail_url` once during that lookup: `maxresdefault.jpg`, then `sddefault.jpg`, then `hqdefault.jpg` on `i.ytimg.com`. A 120 by 90 placeholder is skipped. The chosen URL is cached with the lookup for 12 hours. A failed lookup still uses the `hqdefault.jpg` template and does not probe.
- `Embed` now has `duration`. Other providers still leave `description` and `duration` nil.
- Development Ruby is 3.3.14. Lockfiles move `rack` to 3.2.9, `puma` to 8.2.0, `websocket-driver` to 0.9.2, and `websocket-extensions` to 0.3.0. The dummy moves `image_processing` to `~> 2.0` (2.3.1), `net-ssh` to 7.3.10, and `brakeman` to 8.1.1.
- Compare [v0.7.0...v0.8.0](https://github.com/bowerbird-app/RecordingStudio_external_embed/compare/v0.7.0...v0.8.0).

## 0.7.0

- Pin development and dummy Recording Studio to `v7.8.0` (`~> 7.8`) and Flatpack to `v0.2.0` (`~> 0.2`).
- Move dummy Accessible to `v0.55.0` (`~> 0.55`), Trashable to `v1.2.3` (`~> 1.2`), Cache to `v0.7.1` (`~> 0.7`), Root Switchable to `v0.16.1` (`~> 0.16`), and Metrics to `v0.9.2` (`~> 0.9`). The gemspec still requires `recording_studio` `>= 7.0`, `< 8.0`.
- Hosts MUST run the Recording Studio 7.4, 7.5 and 7.7 migrations if they have not.
- flat_pack 0.2.0 is supported; hosts moving to 0.2 must remove the manual `flat_pack/heroicons` importmap pin and any `flat-pack--icon` controller registration.
- Dummy schema does not copy Recording Studio 7.4's root-type creation index, 7.5's root invariant, or 7.7's root index replacement. Those stay out of this dummy.
- Compare [v0.6.1...v0.7.0](https://github.com/bowerbird-app/RecordingStudio_external_embed/compare/v0.6.1...v0.7.0).

## 0.6.1

- Pin development and dummy Recording Studio to `v7.7.1` and Flatpack to `v0.1.378`.
- Move dummy Accessible to `v0.54.0`, Trashable to `v1.2.0`, Cache to `v0.7.0`, Root Switchable to `v0.16.0`, and Metrics to `v0.9.1`. The gemspec still requires `recording_studio` `>= 7.0`, `< 8.0`.
- Lockfiles move `tailwind_merge` to 1.5.6. Flatpack `v0.1.378` requires `>= 1.5.2`, `< 2`. `view_component` stays 4.19.0 and `minitest` stays on 5.
- Bump dummy `puma` to 8.1.1. 8.0.2 is the version in the Puma advisories fixed by 8.0.3.
- Dummy schema does not copy Recording Studio 7.2's `index_rs_events_on_timeline` or 7.4.0's `index_rs_recordings_on_root_type_created_at_id`. Those indexes are optional. Writes do not need them.
- Dummy schema does not copy Recording Studio 7.5's root invariant migration or 7.7's root index replacement. Those stay out of this dummy.

## 0.6.0

- Require `recording_studio` `>= 7.0`, `< 8.0`.
- Pin development and dummy Recording Studio to `v7.0.0`.
- Move dummy Accessible to `v0.43.1`, Trashable to `v0.16.1`, and Root Switchable to `v0.15.1`. Those tags accept core 7. Flatpack stays `v0.1.366`, Cache stays `v0.6.3`, and Metrics stays `v0.8.0`.
- Dummy seeds and tests create roots with `create_root_recording!`. The root switcher still looks roots up with `root_recording_for`.
- Dummy seed child lookup uses `Recording.kept`. Trashable 0.16 removed `recording_studio_trashable_kept_sql`.
- Bump dummy `msgpack` to 1.8.7 (GHSA-73v3-wf97-vpgj). Bootsnap still allows `~> 1.2`.

## 0.5.0

- YouTube `thumbnail_url` is `https://i.ytimg.com/vi/{id}/hqdefault.jpg`, built from the video id. Resolve still makes no HTTP request. `metadata_status` stays `:none`.
- Providers can declare `thumbnail_host` and a `thumbnail` template. The template host must be one of those hosts. An oEmbed thumbnail replaces it when the response includes one.

## 0.4.0

- Report the oEmbed lookup on `Embed#metadata_status`: `:fetched`, `:none`, `:transient_failure`, or `:failed`. `Embed#metadata_retryable?` is true only for `:transient_failure`.
- `resolve` still returns the embed and does not raise when a lookup fails. Only a `:fetched` lookup is cached. A cache hit reports `:fetched`.

## 0.3.0

- Recognize Vimeo watch, player, and unlisted URLs. The player iframe is built from the video id and, for unlisted videos, the hash. Metadata comes from Vimeo's free oEmbed endpoint.
- Cache successful oEmbed lookups in `Rails.cache` for 12 hours, keyed by provider and canonical URL. Failed lookups are not cached.
- Allow one `{hash}` placeholder, a clause `canonical:` template, and `hash_param:` on a path match.
- When oEmbed returns positive integer `width` and `height`, use them as the frame aspect ratio.
- Pin the dummy kit to Recording Studio `v6.10.0`, Flatpack `v0.1.366`, Accessible `v0.37.0`, Trashable `v0.14.1`, Cache `v0.6.3`, Root Switchable `v0.15.0`, and Metrics `v0.8.0`.
- Copy Recording Studio 6.10's `root_recording_id` events migration into the dummy so event rows keep a root.

## 0.2.2

- Pin the dummy kit to Recording Studio `v6.3.0`, Flatpack `v0.1.341`, Accessible `v0.24.1`, Trashable `v0.12.2`, Cache `v0.6.2`, Root Switchable `v0.11.4`, and Metrics `v0.7.2`.
- Bump Rack to 3.2.8 or newer in both lockfiles (GHSA-2j8w-xcrc-x985, GHSA-5v64-555j-wjxm, GHSA-p8x9-v4hv-2w4g, GHSA-wvg4-6p58-3gh3).
- Drop leftover `UPDATE_SUMMARY.md` and `MIGRATION_NOTES.md`. Hosts keep `UPGRADING.md`.
- Stop asserting a leftover credentials key in the gem credentials test.
- Drop the dummy Bundler widen helper now that sibling tags accept Recording Studio 6.
- Point dummy Root Switchable `config.layout` at the core Default Layout instead of the old `:application_layout` symbol.

## 0.2.1

- Ignore generated SimpleCov output under `coverage/` and `test/dummy/coverage/`.
- Replace leftover gem_template wording in Copilot and agent instructions.
- Record the missing 0.1.2–0.1.7 changelog entries and add `UPGRADING.md` for the Recording Studio 6.1 floor.

## 0.2.0

- Require `recording_studio` 6.1.0 or newer.
- Add `configuration.layout`. Nil uses the host layout, then `recording_studio/default_layout`.
- Dummy screens set the page heading with `content_for` and the back link with `flat_pack_page_nav`.

## 0.1.7

- Pin `recording_studio` to git tag v4.6.0.
- Pin dummy `recording_studio_root_switchable` to v0.9.0 and `recording_studio_accessible` to v0.17.0.

## 0.1.6

- Pin dummy `recording_studio_accessible` to git tag v0.15.0 and install the 0.14.0 host migrations for access constraints and rules.
- Pin `recording_studio` to git tag v4.5.0.
- Pin dummy `recording_studio_root_switchable` to v0.8.0.
- Bump dummy i18n releases of `recording_studio_accessible` and `recording_studio_root_switchable`.

## 0.1.5

- Pin `recording_studio` to git tag v4.4.0.

## 0.1.4

- Pin `recording_studio` to git tag v4.3.0.

## 0.1.3

- Re-key dummy Rails credentials with the shared development master key.
- Write `test/dummy/config/master.key` from `RAILS_MASTER_KEY` in `install.sh`.

## 0.1.2

- Pin `recording_studio` to git tag v4.2.2.

## 0.1.1

- Allow per-clause `embeds_as` overrides on `Provider` path and query matchers.

## 0.1.0

- Resolve an external URL to `RecordingStudio::ExternalEmbed::Embed` or `RecordingStudio::ExternalEmbed::Unresolved`.
- Recognize YouTube watch, youtu.be, Shorts, and embed URLs, and build a `youtube-nocookie` iframe URL from the video id.
- Register another provider with `Provider.define` and `register` without editing the resolver.
- Fetch allowlisted oEmbed metadata and drop provider HTML.
- Render a responsive iframe with `recording_studio_external_embed`.

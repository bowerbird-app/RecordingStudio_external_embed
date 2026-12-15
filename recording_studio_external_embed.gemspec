# frozen_string_literal: true

require_relative "lib/recording_studio_external_embed/version"

Gem::Specification.new do |spec|
  spec.name        = "recording_studio_external_embed"
  spec.version     = RecordingStudio::ExternalEmbed::VERSION
  spec.authors     = ["Bowerbird"]
  spec.homepage    = "https://github.com/bowerbird-app/RecordingStudio_external_embed"
  spec.summary     = "Resolve and render external embeds inside Recording Studio"
  spec.description = "RecordingStudio::ExternalEmbed turns an external URL into a normalized embed " \
                     "and a safe iframe. YouTube, Vimeo, Spotify, and Apple Podcasts are the built-in providers. " \
                     "oEmbed is an allowlisted strategy."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.3.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/bowerbird-app/RecordingStudio_external_embed"
  spec.metadata["changelog_uri"] = "https://github.com/bowerbird-app/RecordingStudio_external_embed/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"].reject do |path|
      path == ".cursor" || path.start_with?(".cursor/")
    end
  end

  spec.add_dependency "rails", "~> 8.1.0"
  spec.add_dependency "recording_studio", ">= 7.0", "< 8.0"
end

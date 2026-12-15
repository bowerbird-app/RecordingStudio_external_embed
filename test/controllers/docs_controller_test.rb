# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"
require_relative "../test_helper"
require_relative "../dummy/config/environment"

require "devise/test/integration_helpers"
require "rails/test_help"

class DocsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  TEST_PASSWORD = "DocsTestPassword!2026"

  setup do
    @user = User.find_or_create_by!(email: "docs-test@example.com") do |user|
      user.password = TEST_PASSWORD
      user.password_confirmation = TEST_PASSWORD
    end

    sign_in @user
  end

  test "install page renders successfully" do
    get docs_install_path
    assert_response :success
    assert_select "h1", text: "Install"
    assert_includes response.body, "recording_studio_external_embed"
    assert_includes response.body, "bowerbird-app/RecordingStudio_external_embed"
    assert_includes response.body, "bundle install"
    assert_includes response.body, "bin/rails generate recording_studio_external_embed:install"
    assert_includes response.body, "/recording_studio_external_embed"
    assert_includes response.body, "config/initializers/recording_studio_external_embed.rb"
    assert_includes response.body, "--mount-path /embeds"
  end

  test "config page renders successfully" do
    get docs_config_path
    assert_response :success
    assert_select "h1", text: "Config"
    assert_includes response.body, "config/initializers/recording_studio_external_embed.rb"
    assert_includes response.body, "config.open_timeout = 1"
    assert_includes response.body, "config.read_timeout = 2"
    assert_includes response.body, "config.max_bytes = 65_536"
    assert_includes response.body, "config.cache_ttl = 12.hours"
    assert_includes response.body, "Rails.cache"
    assert_includes response.body, "dummy host loads"
    assert_includes response.body, "/docs/providers"
  end

  test "providers page renders built-in catalog and registration docs" do
    get docs_providers_path

    assert_response :success
    assert_select "h1", text: "Providers"
    assert_includes response.body, "Registered providers"
    assert_includes response.body, "YouTube, Vimeo, Spotify, and Apple Podcasts"
    refute_includes response.body, "YouTube only"
    assert_includes response.body, "YouTube"
    assert_includes response.body, ":youtube"
    assert_includes response.body, "www.youtube.com"
    assert_includes response.body, "Vimeo"
    assert_includes response.body, ":vimeo"
    assert_includes response.body, "player.vimeo.com"
    assert_includes response.body, "Provider.define"
    assert_includes response.body, "RecordingStudio::ExternalEmbed.register"
    assert_includes response.body, "recording_studio_external_embed(result)"
    assert_includes response.body, "# =&gt; &quot;&quot;"
    assert_includes response.body, "not provider registration"
    assert_includes response.body, "Provider.define DSL"
    assert_includes response.body, "embeds_as(template)"
    assert_includes response.body, "thumbnail_host(*names)"
    assert_includes response.body, "thumbnail(template)"
    assert_includes response.body, "i.ytimg.com"
    assert_includes response.body, "oembed endpoint:"
    assert_includes response.body, "match aspect:"
    assert_select "table", minimum: 1
  end

  test "providers page lists spotify and apple podcasts" do
    get docs_providers_path

    assert_response :success
    assert_includes response.body, "Spotify and Apple Podcasts"
    assert_includes response.body, "open.spotify.com/oembed"
    assert_includes response.body, "itunes.apple.com/lookup"
    assert_includes response.body, "embed.podcasts.apple.com"
    assert_includes response.body, "oembed lookup:"
    assert_includes response.body, ":spotify"
    assert_includes response.body, "open.spotify.com"
    assert_includes response.body, ":apple_podcasts"
    assert_includes response.body, "podcasts.apple.com"
  end

  test "recordable types page renders configured recordables dynamically" do
    summary_data = create_recordable_type_summary_data

    get docs_recordable_types_path
    response_text = response.body.gsub(/\s+/, " ").strip

    assert_response :success
    assert_select "h1", text: "Recordable types"
    assert_includes(
      response.body,
      "The list below comes from RecordingStudio.recordable_declarations and parent/root introspection."
    )
    assert_includes response.body, "Workspace"
    assert_includes response.body, "Folder"
    assert_includes response.body, "Page"
    assert_includes response_text, "Root recordable"
    assert_includes response_text, "Child recordable"
    assert_includes response_text, "Allowed parents: Workspace, Folder"
    assert_includes response_text, summary_data[:workspace]
    assert_includes response_text, summary_data[:folder]
  end

  test "recordable types page includes dummy app defaults" do
    get docs_recordable_types_path

    assert_response :success
    assert_includes response.body, "Workspace"
    assert_includes response.body, "Folder"
    assert_includes response.body, "Page"
  end

  test "recordings tree page renders successfully" do
    workspace = Workspace.create!(name: "Tree Workspace")
    root_recording = create_root_recording_for(workspace)
    folder = Folder.create!(name: "Reference")
    folder_recording = record_child(folder, root_recording, root_recording)
    page = Page.create!(title: "API")
    record_child(page, root_recording, folder_recording)

    get docs_recordings_tree_path

    assert_response :success
    assert_select "h1", text: "Recordings tree"
    assert_includes response.body, "Workspace: Tree Workspace"
    assert_includes response.body, "Folder: Reference"
    assert_includes response.body, "Page: API"
    refute_includes response.body, "Access boundary"
    # Owner grants render as "Access: Admin for <email>". The old bare boundary label does not.
    refute_match(/Access: Admin(?! for )/, response.body)
    assert_select "div[role='tree']", count: 1
    assert_select "[role='treeitem']", minimum: 3
    refute_includes response.body, "Current structure"
    refute_includes response.body, "This tree is generated from RecordingStudio::Recording records"
  end

  test "gem_views page renders successfully" do
    get docs_gem_views_path
    assert_response :success
    assert_select "h1", text: "Gem Views"
    assert_includes response.body, "head :ok"
    assert_includes response.body, "None"
    assert_includes response.body, "recording_studio_external_embed"
    refute_includes response.body, "app/views/recording_studio/external_embed/home/index.html.erb"
    assert_select "table", count: 0
  end

  test "methods page renders successfully" do
    get docs_methods_path
    assert_response :success
    assert_select "h1", text: "Methods"
    assert_includes response.body, "RecordingStudio::ExternalEmbed.resolve"
    assert_includes response.body, "recording_studio_external_embed(embed)"
    assert_includes response.body, "duration"
    refute_includes response.body, "@output_buffer"
    assert_includes response.body, "Provider.define"
    assert_includes response.body, "ExternalEmbed.register"
    assert_includes response.body, "/docs/providers"
    assert_includes response.body, "ExternalEmbed.configure"
    assert_includes response.body, "with_providers"
  end

  test "authenticated docs pages use the recording studio default layout" do
    get docs_install_path

    assert_response :success
    assert_select "body[data-recording-studio-default-layout='true']", count: 1
    assert_select "nav[aria-label='Page navigation']", count: 1
    assert_includes response.body, "data-controller=\"flat-pack--sidebar-layout\""
    assert_includes response.body, "h-screen"
  end

  private

  def create_recordable_type_summary_data
    workspace_recordings_before = RecordingStudio::Recording.where(recordable_type: "Workspace").count
    workspaces_before = Workspace.count
    folder_recordings_before = RecordingStudio::Recording.where(recordable_type: "Folder").count
    folders_before = Folder.count

    workspace = Workspace.create!(name: "Counted Workspace")
    2.times do
      create_root_recording_for(Workspace.create!(name: "Counted Workspace #{SecureRandom.hex(4)}"))
    end

    root_recording = create_root_recording_for(workspace)
    folder = Folder.create!(name: "Counted Folder")
    record_child(folder, root_recording, root_recording)

    {
      workspace: recordable_type_summary(
        workspace_recordings_before + 3,
        workspaces_before + 3
      ),
      folder: recordable_type_summary(
        folder_recordings_before + 1,
        folders_before + 1
      )
    }
  end

  def recordable_type_summary(recording_count, recordable_count)
    "#{ActionController::Base.helpers.pluralize(recording_count, 'recording')} point to this type " \
      "• #{ActionController::Base.helpers.pluralize(recordable_count, 'recordable')} in the database"
  end

  def create_root_recording_for(recordable)
    previous_actor = Current.actor
    Current.actor = @user
    RecordingStudio.create_root_recording!(recordable)
  ensure
    Current.actor = previous_actor
  end

  def record_child(recordable, root_recording, parent_recording)
    previous_actor = Current.actor
    Current.actor = @user
    RecordingStudio.record!(
      action: "created",
      recordable: recordable,
      root_recording: root_recording,
      parent_recording: parent_recording
    ).recording
  ensure
    Current.actor = previous_actor
  end
end

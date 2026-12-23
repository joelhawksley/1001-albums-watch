#!/usr/bin/env ruby
require "xcodeproj"

Dir.chdir(File.expand_path("..", __dir__))
project = Xcodeproj::Project.new("WatchAlbums.xcodeproj")
target = project.new_target(:application, "WatchAlbums", :watchos, "10.0")
Dir["Apps/Watch/*.swift"].sort.each do |path|
  target.source_build_phase.add_file_reference(project.main_group.new_file(path))
end
target.resources_build_phase.add_file_reference(project.main_group.new_file("Apps/Watch/Assets.xcassets"))

package = project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
package.relative_path = "."
project.root_object.package_references << package
dependency = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
dependency.package = package
dependency.product_name = "AlbumsCore"
target.package_product_dependencies << dependency
build_file = project.new(Xcodeproj::Project::Object::PBXBuildFile)
build_file.product_ref = dependency
target.frameworks_build_phase.files << build_file

target.build_configurations.each do |config|
  config.build_settings.merge!(
    "ASSETCATALOG_COMPILER_APPICON_NAME" => "AppIcon",
    "CODE_SIGN_STYLE" => "Automatic",
    "CURRENT_PROJECT_VERSION" => "1",
    "GENERATE_INFOPLIST_FILE" => "YES",
    "INFOPLIST_KEY_CFBundleDisplayName" => "WatchAlbums",
    "INFOPLIST_KEY_WKApplication" => "YES",
    "INFOPLIST_KEY_WKWatchOnly" => "YES",
    "MARKETING_VERSION" => "0.1.0",
    "PRODUCT_BUNDLE_IDENTIFIER" => "com.joelhawksley.albumswatch",
    "SDKROOT" => "watchos",
    "SUPPORTED_PLATFORMS" => "watchos watchsimulator",
    "SWIFT_VERSION" => "6.0",
    "TARGETED_DEVICE_FAMILY" => "4",
    "WATCHOS_DEPLOYMENT_TARGET" => "10.0"
  )
  config.build_settings.delete("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME")
end

project.predictabilize_uuids
project.save
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(target)
scheme.set_launch_target(target)
scheme.save_as(project.path, "WatchAlbums", true)

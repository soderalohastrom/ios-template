platform :ios, '13.0'
use_frameworks!

target 'SimpleIOSApp' do
  pod 'Porcupine-iOS', '~> 3.0.0'
end

# Fix duplicate resource file conflicts
post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      # Exclude duplicate resource files
      if target.name == 'ios-voice-processor'
        resources_build_phase = target.build_phases.find { |phase| phase.class == Xcodeproj::Project::Object::PBXResourcesBuildPhase }
        if resources_build_phase
          resources_build_phase.files.each do |file|
            if file.file_ref.path == 'LICENSE' || file.file_ref.path == 'README.md'
              resources_build_phase.remove_file_reference(file.file_ref)
            end
          end
        end
      end
    end
  end
end
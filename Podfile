platform :ios, '13.0'
use_frameworks!
install! 'cocoapods', :disable_input_output_paths => true

target 'SimpleIOSApp' do
  # pod 'Porcupine-iOS', '~> 3.0.4'  # Temporarily disabled — dSYM gap blocks App Store upload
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

  # Make [CP] Embed Pods Frameworks rsync resilient on protected filesystems.
  pods_root = installer.sandbox.root
  script_candidates = Dir.glob(
    File.join(pods_root, '{Target Support Files,Targets Support Files}', '{Pods-SimpleIOSApp,Porcupine-iOS}', '*frameworks*.sh')
  )
  script_candidates += Dir.glob(
    File.join(pods_root, 'Pods', 'Porcupine-iOS', 'Support Files', '*frameworks*.sh')
  )

  script_candidates.each do |script_path|
    next unless File.exist?(script_path)

    script_content = File.read(script_path)
    updated = script_content.gsub('rsync --delete -av', 'rsync -av --inplace --no-perms --no-times --no-owner --no-group')
    if updated != script_content
      File.write(script_path, updated)
      script_content = updated
    end

    File.chmod(0755, script_path)
  end

  # Disable user script sandboxing for user targets so CocoaPods scripts can access files.
  installer.aggregate_targets.each do |aggregate_target|
    user_project = aggregate_target.user_project
    next unless user_project

    user_project.targets.each do |user_target|
      user_target.build_configurations.each do |config|
        config.build_settings['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
      end

      script_phase = user_target.shell_script_build_phases.find { |phase| phase.name == '[CP] Embed Pods Frameworks' }
      next unless script_phase

      script_phase.shell_script = "\"${PODS_ROOT}/Target Support Files/Pods-SimpleIOSApp/Pods-SimpleIOSApp-frameworks.sh\""
      script_phase.shell_path = '/bin/sh'
    end

    user_project.save
  end
end

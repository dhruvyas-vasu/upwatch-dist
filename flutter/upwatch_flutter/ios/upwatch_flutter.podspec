Pod::Spec.new do |s|
  s.name             = 'upwatch_flutter'
  s.version          = '0.1.0'
  s.summary          = 'Upwatch crash and error reporting for Flutter apps.'
  s.description      = 'Reports Dart errors and native crashes of Flutter apps to Upwatch, through the Upwatch iOS SDK.'
  s.homepage         = 'https://upwatch.vasundharasolutions.com'
  s.author           = { 'Vasundhara Solutions' => 'https://upwatch.vasundharasolutions.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'upwatch_flutter/Sources/upwatch_flutter/**/*.swift'
  s.resource_bundles = { 'upwatch_flutter_privacy' => ['upwatch_flutter/Sources/upwatch_flutter/PrivacyInfo.xcprivacy'] }
  # The Upwatch iOS SDK as a binary (closed source); built into Frameworks/ by tool/build_native_sdks.sh.
  s.vendored_frameworks = 'upwatch_flutter/Frameworks/Upwatch.xcframework'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end

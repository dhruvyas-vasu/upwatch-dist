Pod::Spec.new do |s|
  s.name                = 'Upwatch'
  s.version             = '0.4.2'
  s.summary             = 'Crash and error reporting, app hangs and release health for iOS apps.'
  s.homepage            = 'https://upwatch.vasundharasolutions.com'
  s.license             = { :type => 'Proprietary', :text => 'Copyright Vasundhara Solutions. All rights reserved.' }
  s.author              = { 'Vasundhara Solutions' => 'https://upwatch.vasundharasolutions.com' }
  s.platform            = :ios, '13.0'
  s.source              = { :http => 'https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.2/Upwatch.xcframework.zip', :sha256 => '169ff0e2b9798a78e5f60417375892cca9f76f0f21ef7723b2efc12c8c9be7a1' }
  s.vendored_frameworks = 'Upwatch.xcframework'
end

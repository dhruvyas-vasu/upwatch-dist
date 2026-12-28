Pod::Spec.new do |s|
  s.name                = 'Upwatch'
  s.version             = '0.5.0'
  s.summary             = 'Crash and error reporting, app hangs and release health for iOS apps.'
  s.homepage            = 'https://upwatch.vasundharasolutions.com'
  s.license             = { :type => 'Proprietary', :text => 'Copyright Vasundhara Solutions. All rights reserved.' }
  s.author              = { 'Vasundhara Solutions' => 'https://upwatch.vasundharasolutions.com' }
  s.platform            = :ios, '13.0'
  s.source              = { :http => 'https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.5.0/Upwatch.xcframework.zip', :sha256 => 'c31f75905101bf6e9aabc4c3d34c333e8c36e043a78d17882df34d1a4ae48611' }
  s.vendored_frameworks = 'Upwatch.xcframework'
end

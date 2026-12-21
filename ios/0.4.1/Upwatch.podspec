Pod::Spec.new do |s|
  s.name                = 'Upwatch'
  s.version             = '0.4.1'
  s.summary             = 'Crash and error reporting, app hangs and release health for iOS apps.'
  s.homepage            = 'https://upwatch.vasundharasolutions.com'
  s.license             = { :type => 'Proprietary', :text => 'Copyright Vasundhara Solutions. All rights reserved.' }
  s.author              = { 'Vasundhara Solutions' => 'https://upwatch.vasundharasolutions.com' }
  s.platform            = :ios, '13.0'
  s.source              = { :http => 'https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.1/Upwatch.xcframework.zip', :sha256 => 'a39d7021b5610c0afbfdcaf86aa6afa25b1f450d3ed4789bbe8eae21506331c1' }
  s.vendored_frameworks = 'Upwatch.xcframework'
end

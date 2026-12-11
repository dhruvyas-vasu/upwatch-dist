Pod::Spec.new do |s|
  s.name                = 'Upwatch'
  s.version             = '0.4.0'
  s.summary             = 'Crash and error reporting, app hangs and release health for iOS apps.'
  s.homepage            = 'https://upwatch.vasundharasolutions.com'
  s.license             = { :type => 'Proprietary', :text => 'Copyright Vasundhara Solutions. All rights reserved.' }
  s.author              = { 'Vasundhara Solutions' => 'https://upwatch.vasundharasolutions.com' }
  s.platform            = :ios, '13.0'
  s.source              = { :http => 'https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.0/Upwatch.xcframework.zip', :sha256 => '8857c9684038a6b04203fcfa8aada4de345874f3a8948cdc439c9954217bd55c' }
  s.vendored_frameworks = 'Upwatch.xcframework'
end

Pod::Spec.new do |s|
  s.name = 'MKTextInput'
  s.version = '1.0.0'
  s.summary = 'UITextField 与 UITextView 的输入校验和选区管理'
  s.homepage = 'https://github.com/Fushanshui-j/MKTextInput'
  s.author = 'Fushanshui'
  s.license = { :type => 'Proprietary', :file => 'LICENSE' }
  s.source = { :git => 'https://github.com/Fushanshui-j/MKTextInput.git', :tag => s.version.to_s }
  s.ios.deployment_target = '16.0'
  s.swift_version = '6.0'
  s.source_files = 'Sources/MKTextInput/**/*.swift'
end

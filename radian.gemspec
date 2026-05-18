Gem::Specification.new do |s|
  s.name        = 'radian'
  s.version     = '2.0.0'
  s.summary     = 'Gaming sensitivity calibration tool for Linux'
  s.author      = 'Diabloget'
  s.license     = 'GPL-3.0-or-later'
  s.files       = Dir['lib/**/*.rb', 'bin/*', 'data/*']
  s.executables = ['radian']

  s.add_runtime_dependency 'ruby-dbus', '>= 0.25.0'
  s.add_runtime_dependency 'gtk4', '>= 4.2.5'
  s.add_runtime_dependency 'rexml', '>= 3.4.4'
end
# frozen_string_literal: true

require 'fileutils'
require 'json'

module Radian
  # Holds keybind config and named profiles.
  # Persisted to $XDG_CONFIG_HOME/radian/radian.json
  class Config
    DEFAULTS = {
      binds: {
        test_360:   'ALT+R',
        add_50:     'ALT+E',
        sub_50:     'ALT+Q',
        fine_plus:  'ALT+D',
        fine_minus: 'ALT+A',
        cancel:     'ALT+C'
      },
      profiles: [{ name: 'Default', counts: 10_000 }]
    }.freeze

    attr_accessor :binds, :profiles

    def initialize
      @binds    = DEFAULTS[:binds].dup
      @profiles = DEFAULTS[:profiles].map(&:dup)
      load
      migrate_legacy_binds
    end

    def config_path
      base = ENV['XDG_CONFIG_HOME'] || File.join(Dir.home, '.config')
      dir  = File.join(base, 'radian')
      FileUtils.mkdir_p(dir)
      File.join(dir, 'radian.json')
    end

    def save
      data = { binds: @binds, profiles: @profiles }
      File.write(config_path, JSON.pretty_generate(data))
    rescue => e
      warn "Config save failed: #{e.message}"
    end

    def load
      return unless File.exist?(config_path)

      data = JSON.parse(File.read(config_path), symbolize_names: true)
      @binds    = data[:binds]    if data[:binds]
      @profiles = data[:profiles] if data[:profiles]
    rescue => e
      warn "Config load failed: #{e.message}, using defaults"
    end

    def save_profile(name, counts)
      existing = @profiles.find { |p| p[:name] == name }
      if existing
        existing[:counts] = counts
      else
        @profiles << { name: name, counts: counts }
      end
      save
    end

    private

    # Silently upgrade old KEY_* or stale SHIFT+ binds to current ALT+ defaults.
    def migrate_legacy_binds
      has_legacy = @binds.any? do |_, v|
        val = v.to_s
        val.start_with?('KEY_') || val.start_with?('SHIFT+')
      end
      return unless has_legacy

      warn 'Migrating legacy binds to current ALT+ defaults'
      @binds = DEFAULTS[:binds].dup
      save
    end
  end
end
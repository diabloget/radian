# frozen_string_literal: true

require 'dbus'
require 'securerandom'

module Radian
  class PortalInput
    PORTAL_DEST = 'org.freedesktop.portal.Desktop'
    PORTAL_PATH = '/org/freedesktop/portal/desktop'

    attr_reader :ready

    def initialize
      @bus              = DBus::SessionBus.instance
      @service          = @bus[PORTAL_DEST]
      @obj              = @service[PORTAL_PATH]
      @rd_session       = nil
      @gs_session       = nil
      @ready            = false
      @shortcut_handler = nil
      @cancel_move      = false
      @move_thread      = nil
      @on_ready         = nil
      @registered_shortcut_ids = []
    end

    def gs_session_ready?
      !@gs_session.nil?
    end

    def request_remote_desktop(&on_ready)
      @on_ready = on_ready
      setup_remote_desktop
    end

    def request_global_shortcuts(&on_ready)
      @on_ready = on_ready
      setup_global_shortcuts
    end

    # Bind a single shortcut (or a small set) to the portal.
    # shortcuts: Hash { id => preferred_trigger_string }
    # parent_window: Wayland/X11 window identifier string (or '')
    # &on_result: optional callback receiving (success, shortcut_results)
    def register_shortcuts(shortcuts, parent_window: '', &on_result)
      return if @gs_session.nil?

      iface = @obj['org.freedesktop.portal.GlobalShortcuts']
      token = "radian_bind_#{SecureRandom.hex(4)}"

      # Map internal IDs to user-friendly descriptions and presets
      descriptions = {
        'test_360'   => 'Test 360 movement',
        'add_50'     => 'Add 50 counts',
        'sub_50'     => 'Subtract 50 counts',
        'fine_plus'  => 'Fine tune +1',
        'fine_minus' => 'Fine tune -1',
        'cancel'     => 'Cancel movement'
      }

      portal_shortcuts = shortcuts.map do |id, preset|
        @registered_shortcut_ids << id.to_s unless @registered_shortcut_ids.include?(id.to_s)
        opts = {
          'description' => DBus.variant('s', descriptions[id.to_s] || id.to_s),
          'preferred_trigger' => DBus.variant('s', preset)
        }
        # Also set trigger_description for display in the portal UI
        opts['trigger_description'] = DBus.variant('s', preset) unless preset.empty?
        [id.to_s, opts]
      end

      handle_path = iface.BindShortcuts(
        @gs_session.path,
        portal_shortcuts,
        parent_window,
        { 'handle_token' => token }
      )

      listen_for_response(handle_path) do |results|
        bound = results['shortcuts'] if results.is_a?(Hash)
        puts "BindShortcuts OK — bound: #{bound.inspect}"

        # Verify persistence via ListShortcuts
        list_shortcuts do |listed|
          puts "ListShortcuts verification: #{listed.inspect}"
          on_result&.call(true, listed)
        end
      end
    rescue DBus::Error => e
      warn "register_shortcuts failed: #{e.message}"
      on_result&.call(false, nil)
    end

    # Query the portal for all shortcuts currently bound in this session.
    def list_shortcuts(&on_result)
      return unless @gs_session

      iface = @obj['org.freedesktop.portal.GlobalShortcuts']
      token = "radian_list_#{SecureRandom.hex(4)}"
      handle_path = iface.ListShortcuts(@gs_session.path, { 'handle_token' => token })

      listen_for_response(handle_path) do |results|
        shortcuts = results['shortcuts'] if results.is_a?(Hash)
        on_result&.call(shortcuts)
      end
    rescue DBus::Error => e
      warn "list_shortcuts failed: #{e.message}"
      on_result&.call(nil)
    end
    # Open the system shortcuts configuration dialog (portal v2).
    def configure_shortcuts(parent_window: '', &on_result)
      unless @gs_session
        on_result&.call(false, 'Global Shortcuts session not ready.')
        return
      end

      iface = @obj['org.freedesktop.portal.GlobalShortcuts']
      token = "radian_config_#{SecureRandom.hex(4)}"

      # We rescue StandardError instead of just DBus::Error because if the user's
      # portal backend does not support ConfigureShortcuts, ruby-dbus will raise a NoMethodError.
      handle_path = iface.ConfigureShortcuts(
        @gs_session.path,
        parent_window,
        { 'handle_token' => DBus.variant('s', token) }
      )
      
      listen_for_response(handle_path) do |results|
        puts 'ConfigureShortcuts dialog finished'
        on_result&.call(true, nil)
      end
    rescue NoMethodError => e
      warn "configure_shortcuts unsupported by portal: #{e.message}"
      on_result&.call(false, "Your desktop environment's portal doesn't support opening the shortcuts menu yet.")
    rescue StandardError => e
      warn "configure_shortcuts failed: #{e.class} - #{e.message}"
      on_result&.call(false, e.message)
    end


    def on_shortcut(&block); @shortcut_handler = block; end

    def move_mouse(total_pixels)
      return unless @rd_session && @ready
      @cancel_move = false
      @move_thread&.kill
      @move_thread = Thread.new do
        moved = 0
        rd_iface = @obj['org.freedesktop.portal.RemoteDesktop']
        while moved < total_pixels && !@cancel_move
          step = [10, total_pixels - moved].min
          # Horizontal relative movement
          rd_iface.NotifyPointerMotion(@rd_session.path, {}, step.to_f, 0.0)
          moved += step
          sleep(0.001)
        end
      rescue DBus::Error => e
        warn "move_mouse error: #{e.message}"
      end
    end

    def cancel_movement; @cancel_move = true; @move_thread&.kill; end

    def poll
      @main = DBus::Main.new if @main.nil?
      @bus.dispatch_message_queue
    rescue => e
      warn "poll error: #{e.message}"
    end

    private

    def setup_remote_desktop
      iface = @obj['org.freedesktop.portal.RemoteDesktop']
      token = "radian_rd_v1"
      handle_path = iface.CreateSession({ 'session_handle_token' => token, 'handle_token' => token })

      listen_for_response(handle_path) do |results|
        @rd_session = @bus[PORTAL_DEST][results['session_handle']]
        select_rd_devices
      end
    end

    def select_rd_devices
      iface = @obj['org.freedesktop.portal.RemoteDesktop']
      token = "radian_select_v1"
      # Request Pointer (2)
      handle_path = iface.SelectDevices(@rd_session.path, { 'handle_token' => token, 'types' => DBus.variant('u', 2) })

      listen_for_response(handle_path) { start_rd_session }
    end

    def start_rd_session
      iface = @obj['org.freedesktop.portal.RemoteDesktop']
      token = "radian_rd_start"
      handle_path = iface.Start(@rd_session.path, '', { 'handle_token' => token })
      listen_for_response(handle_path) do
        @ready = true
        @on_ready&.call(true, nil)
      end
    end

    def setup_global_shortcuts
      iface = @obj['org.freedesktop.portal.GlobalShortcuts']
      token = "radian_gs_v1"
      handle_path = iface.CreateSession({ 'session_handle_token' => token, 'handle_token' => token })

      listen_for_response(handle_path) do |results|
        @gs_session = @bus[PORTAL_DEST][results['session_handle']]
        gs_iface = @obj['org.freedesktop.portal.GlobalShortcuts']
        gs_iface.on_signal('Activated') do |session_handle, shortcut_id, _|
          @shortcut_handler&.call(shortcut_id) if session_handle == @gs_session.path
        end
        puts 'Portal sessions ready'
        @on_ready&.call(true, nil)
      end
    end

    # DEFINITIVE IMPLEMENTATION FOR PORTALS
    def listen_for_response(handle_path, &block)
      # 1. Get the proxy object
      req_obj = @bus[PORTAL_DEST][handle_path]
      
      # 2. Hack to skip introspection (the source of the crash)
      req_obj.instance_variable_set(:@introspected, true)
      
      # 3. Inject the interface manually into the object's internal Hash
      iface_name = 'org.freedesktop.portal.Request'
      interfaces_hash = req_obj.instance_variable_get(:@interfaces)
      
      # Force it to be a Hash if for some reason the gem converted it to an Array
      unless interfaces_hash.is_a?(Hash)
        interfaces_hash = {}
        req_obj.instance_variable_set(:@interfaces, interfaces_hash)
      end

      unless interfaces_hash.key?(iface_name)
        iface = DBus::ProxyObjectInterface.new(req_obj, iface_name)
        interfaces_hash[iface_name] = iface
      end

      # 4. Connect the 'Response' signal
      req_obj[iface_name].on_signal('Response') do |response, results|
        if response.zero?
          block.call(results)
        else
          @on_ready&.call(false, "Portal error code: #{response}")
        end
      end
    rescue DBus::Error => e
      warn "D-Bus session error: #{e.message}"
    end
  end
end
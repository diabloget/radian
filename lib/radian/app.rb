require 'gtk4'
require_relative 'config'
require_relative 'portal_input'
require_relative 'virtual_mouse'

module Radian
  class App
    SHORTCUT_ACTIONS = {
      'test_360'   => 'Test 360 movement',
      'add_50'     => 'Add 50 counts',
      'sub_50'     => 'Subtract 50 counts',
      'fine_plus'  => 'Fine tune +1',
      'fine_minus' => 'Fine tune -1',
      'cancel'     => 'Cancel movement'
    }.freeze

    def initialize
      @cfg    = Config.new
      @portal = PortalInput.new
      @mouse  = VirtualMouse.new(@portal)
      @counts = @cfg.profiles.first[:counts]
      @parent_window_handle = ''
      @bind_status_labels   = {}   # id => Gtk::Label
    end

    def run
      GLib.set_prgname('io.github.diabloget.radian')
      GLib.set_application_name('Radian')

      @gtk_app = Gtk::Application.new(
        'io.github.diabloget.radian',
        Gio::ApplicationFlags::FLAGS_NONE
      )

      @gtk_app.signal_connect('activate') { build_window }
      @gtk_app.signal_connect('shutdown') { exit(0) }
      
      @gtk_app.run
    end

    private

    # Portal

    def start_polling
      # Poll DBus on every GTK idle cycle
      GLib::Idle.add do
        @portal.poll
        true  # keep firing
      end

      @portal.on_shortcut do |id|
        GLib::Idle.add do
          handle_shortcut(id)
          false
        end
      end
    end

    def try_init_rd
      @portal.request_remote_desktop do |ok, err|
        if ok
          check_onboarding_completion
        else
          show_dialog('Error', "Remote Desktop failed: #{err}")
        end
      end
      start_polling
    end

    def try_init_gs
      @portal.request_global_shortcuts do |ok, err|
        if ok
          # Auto-register all shortcuts with preferred_triggers on session ready
          auto_register_all_shortcuts
          check_onboarding_completion
        else
          show_dialog('Error', "Shortcuts failed: #{err}")
        end
      end
      start_polling
    end

    # Register all shortcuts in bulk so the portal knows about them.
    # Uses preferred_trigger so KDE has valid presets even without manual recording.
    def auto_register_all_shortcuts
      all_shortcuts = {}
      SHORTCUT_ACTIONS.each_key do |id|
        all_shortcuts[id] = @cfg.binds[id.to_sym]&.to_s || ''
      end
      @portal.register_shortcuts(
        all_shortcuts,
        parent_window: @parent_window_handle
      ) do |success, listed|
        if success
          GLib::Idle.add do
            refresh_bind_status_labels(listed)
            false
          end
        end
      end
    end

    def check_onboarding_completion
      if @portal.ready && @portal.gs_session_ready?
        @stack.visible_child_name = 'main'
      end
    end

    def handle_shortcut(id)
      puts "handle_shortcut called with #{id}"
      case id
      when 'test_360'   then @mouse.do_360(@counts)
      when 'add_50'     then update_counts(@counts + 50)
      when 'sub_50'     then update_counts(@counts - 50)
      when 'fine_plus'  then update_counts(@counts + 1)
      when 'fine_minus' then update_counts(@counts - 1)
      when 'cancel'     then @mouse.cancel
      end
    end

    # Window 

    def build_window
      @win = Gtk::ApplicationWindow.new(@gtk_app)
      @win.title       = 'Radian'
      @win.set_default_size(420, 340)
      @win.set_resizable(false)

      @win.signal_connect('close-request') do
        @gtk_app.quit
        true
      end

      apply_css

      @stack = Gtk::Stack.new
      @stack.transition_type = Gtk::StackTransitionType::SLIDE_LEFT_RIGHT

      @stack.add_named(build_onboarding_page, 'onboarding')
      @stack.add_named(build_main_page(@stack), 'main')
      @stack.add_named(build_settings_page(@stack), 'settings')

      @stack.visible_child_name = @portal.ready ? 'main' : 'onboarding'

      @win.child = @stack
      @win.present

      # Export the Wayland surface handle after the window is mapped
      @win.signal_connect('realize') do
        export_wayland_handle
      end
    end

    def apply_css
      css = Gtk::CssProvider.new
      css.load_from_string(<<~CSS)
        window {
          background-color: #1e1e23;
          font-size: 15px; 
        }
        .panel {
          background-color: #2d2d32;
          border-radius: 8px;
          padding: 12px;
        }
        .accent-btn {
          background: #007acc;
          color: white;
          font-weight: bold;
          border-radius: 6px;
          padding: 8px 16px;
        }
        .accent-btn:hover { background: #1a8cd8; }
        .ghost-btn {
          background: #3c3c41;
          color: #e6e6e6;
          border-radius: 6px;
          padding: 6px 14px;
        }
        .ghost-btn:hover { background: #4a4a50; }
        
        /* NUEVO: Clase específica para el botón de menú con menos padding */
        .menu-btn {
          padding: 4px 10px;
        }
        
        label {
          color: #e6e6e6;
        }
        .title-label {
          color: #007acc;
          font-size: 29px; /* Subido levemente de 26px a 29px */
          font-weight: bold;
        }
        .section-title {
          font-size: 22px; /* Subido levemente de 20px a 22px */
          font-weight: bold;
        }
        entry {
          background-color: #3c3c41;
          color: #e6e6e6;
          border-radius: 6px;
          padding: 6px;
        }
        combobox button {
          background-color: #3c3c41;
          color: #e6e6e6;
        }
        .info-box {
          background-color: #2d2d32;
          border-radius: 6px;
          padding: 10px;
          color: #e6e6e6;
          font-size: 14px; /* Subido de 13px a 14px */
        }
      CSS
      Gtk::StyleContext.add_provider_for_display(
        Gdk::Display.default,
        css,
        Gtk::StyleProvider::PRIORITY_APPLICATION
      )
    end

    # ── Onboarding Page ────────────────────────────────────────────────── #

    def build_onboarding_page
      box = Gtk::Box.new(:vertical, 12)
      box.margin_top = box.margin_bottom = box.margin_start = box.margin_end = 30
      box.valign = :center

      title = Gtk::Label.new('Welcome to Radian')
      title.add_css_class('title-label')
      box.append(title)

      desc = Gtk::Label.new(
        "To match your sensitivity, Radian requires permission to simulate horizontal mouse movements " \
        "and listen for your assigned shortcuts. Both actions are securely handled by your System's XDG Portals."
      )
      desc.wrap = true
      desc.justify = :center
      desc.max_width_chars = 45  
      desc.margin_start = 20     
      desc.margin_end = 20       
      box.append(desc)

      box.append(spacer(10))

      rd_btn = Gtk::Button.new(label: '1. Enable Input Access')
      rd_btn.add_css_class('accent-btn')
      rd_btn.signal_connect('clicked') do
        try_init_rd
        rd_btn.sensitive = false
      end
      box.append(rd_btn)

      gs_btn = Gtk::Button.new(label: '2. Enable Shortcut Access')
      gs_btn.add_css_class('accent-btn')
      gs_btn.signal_connect('clicked') do
        try_init_gs
        gs_btn.sensitive = false
      end
      box.append(gs_btn)
      box.append(spacer(45))

      box
    end

    # ── Main Page ─────────────────────────────────────────────────────── #

    def build_main_page(stack)
      box = Gtk::Box.new(:vertical, 0)
      box.margin_top    = 42 # Modificado: Aleja el título del borde superior para centrar más el cuerpo
      box.margin_bottom = 20
      box.margin_start  = 20
      box.margin_end    = 20

      # Header row
      header = Gtk::Box.new(:horizontal, 8)

      menu_btn = Gtk::Button.new(label: 'MENU')
      menu_btn.add_css_class('ghost-btn')
      menu_btn.add_css_class('menu-btn') # NUEVO: Aplica el padding más pequeño
      menu_btn.signal_connect('clicked') { stack.visible_child_name = 'settings' }

      title_container = Gtk::Box.new(:vertical, 2)
      title_container.hexpand = true
      title_container.halign  = :center

      title = Gtk::Label.new('Match your sens')
      title.add_css_class('title-label')
      title.halign = :center
      title.margin_end = 24 # NUEVO: Truco de diseño para empujar "with Radian" levemente hacia la derecha

      subtitle = Gtk::Label.new
      subtitle.use_markup = true
      subtitle.markup = "<span foreground='#b0b0b5'>with</span> <span foreground='#ff3b30' weight='bold'>Radian</span>"
      subtitle.halign = :end

      title_container.append(title)
      title_container.append(subtitle)

      header.append(menu_btn)
      header.append(title_container)
      box.append(header)

      box.append(spacer(16))

      # Profile dropdown
      profile_label = Gtk::Label.new('Profile')
      profile_label.halign = :start
      box.append(profile_label)
      box.append(spacer(4))

      @profile_combo = Gtk::ComboBoxText.new
      @cfg.profiles.each { |p| @profile_combo.append_text(p[:name]) }
      @profile_combo.active = 0
      @profile_combo.signal_connect('changed') { load_selected_profile }
      box.append(@profile_combo)

      box.append(spacer(16))

      # Raw counts
      counts_label = Gtk::Label.new('Raw Counts')
      counts_label.halign = :start
      box.append(counts_label)
      box.append(spacer(4))

      @counts_entry = Gtk::Entry.new
      @counts_entry.text = @counts.to_s
      @counts_entry.input_purpose = :number
      @counts_entry.signal_connect('changed') do
        val = @counts_entry.text.to_i
        @counts = [val, 0].max
      end
      box.append(@counts_entry)

      box.append(spacer(16))

      # Profile name
      name_label = Gtk::Label.new('Profile Name')
      name_label.halign = :start
      box.append(name_label)
      box.append(spacer(4))

      @profile_name_entry = Gtk::Entry.new
      @profile_name_entry.text = @cfg.profiles.first[:name]
      box.append(@profile_name_entry)

      box.append(spacer(20))

      # Save button
      save_btn = Gtk::Button.new(label: 'SAVE PROFILE')
      save_btn.add_css_class('accent-btn')
      save_btn.signal_connect('clicked') { save_profile }
      box.append(save_btn)

      box
    end

    # ── Settings Page ─────────────────────────────────────────────────── #

    def build_settings_page(stack)
      box = Gtk::Box.new(:vertical, 0)
      box.margin_top    = 20
      box.margin_bottom = 20
      box.margin_start  = 20
      box.margin_end    = 20

      # Header
      header = Gtk::Box.new(:horizontal, 8)

      back_btn = Gtk::Button.new(label: 'BACK')
      back_btn.add_css_class('ghost-btn')
      back_btn.signal_connect('clicked') do
        stack.visible_child_name = 'main'
        @cfg.save
      end

      title = Gtk::Label.new('Keybinds')
      title.add_css_class('section-title')
      title.hexpand = true
      title.halign  = :center

      header.append(back_btn)
      header.append(title)
      box.append(header)

      box.append(spacer(20))

      # Info
      info = Gtk::Label.new(
        "Shortcuts are automatically registered on startup.\n" \
        "Press Configure to change them in System Settings."
      )
      info.add_css_class('info-box')
      info.wrap      = true
      info.xalign    = 0
      box.append(info)

      box.append(spacer(16))

      # "Configure Shortcuts" button — opens KDE System Settings or GNOME Control Center
      configure_btn = Gtk::Button.new(label: '⚙  Configure Shortcuts')
      configure_btn.add_css_class('accent-btn')
      configure_btn.signal_connect('clicked') do
        error_title = 'Unable to open Shortcuts'
        error_msg = "Could not open settings via the corresponding XDG portal, this is a newer feature that is not fully supported yet.\n\nPlease open your system keyboard shortcuts manually."
        
        begin
          @portal.configure_shortcuts(parent_window: @parent_window_handle) do |success, _err_msg|
            unless success
              show_dialog(error_title, error_msg)
            end
          end
        rescue => e
          warn "Portal error: #{e.message}"
          show_dialog(error_title, error_msg)
        end
      end
      box.append(configure_btn)

      box.append(spacer(20))

      # Shortcut status list (read-only, shows current bindings)
      SHORTCUT_ACTIONS.each do |id, desc|
        row = Gtk::Box.new(:horizontal, 10)

        lbl = Gtk::Label.new(desc)
        lbl.hexpand = true
        lbl.halign = :start
        row.append(lbl)

        # Status label showing current trigger
        status_lbl = Gtk::Label.new(@cfg.binds[id.to_sym] || '—')
        status_lbl.add_css_class('ghost-btn')
        @bind_status_labels[id] = status_lbl
        row.append(status_lbl)

        box.append(row)
        box.append(spacer(6))
      end

      box.append(spacer(20))

      # Footer link
      footer_btn = Gtk::Button.new(label: 'Created by Diabloget')
      footer_btn.add_css_class('ghost-btn')
      footer_btn.signal_connect("clicked") do
        popover = Gtk::Popover.new
        popover.parent = footer_btn
        
        # Crear el cuadro de texto para copiar el enlace
        link_entry = Gtk::Entry.new
        link_entry.text = "https://github.com/diabloget/radian"
        link_entry.editable = false 
        link_entry.has_frame = false       
        # Configurar contenedor
        popover.child = link_entry
        popover.popup 

      end
      box.append(footer_btn)

      box
    end

    # ── Helpers ───────────────────────────────────────────────────────── #

    def spacer(height)
      s = Gtk::Box.new(:vertical, 0)
      s.height_request = height
      s
    end


    # Attempt to export the Wayland surface handle for parent_window.
    # Falls back silently to '' on X11 or if the API is unavailable.
    def export_wayland_handle
      return unless @win

      surface = @win.surface
      return unless surface

      begin
        # Check if running on Wayland (Gdk::Wayland::Toplevel exists)
        if defined?(Gdk::Wayland) && surface.is_a?(Gdk::Wayland::Toplevel)
          surface.export_handle do |_toplevel, handle|
            @parent_window_handle = "wayland:#{handle}"
            puts "Exported Wayland handle: #{@parent_window_handle}"
          end
        else
          puts 'Not running on Wayland or Gdk::Wayland not available — using empty parent_window'
        end
      rescue => e
        warn "export_wayland_handle failed: #{e.message}"
      end
    end

    # Update the status label for a single shortcut after a successful bind.
    def update_bind_status(id, listed_shortcuts)
      return unless listed_shortcuts.is_a?(Array)

      listed_shortcuts.each do |shortcut_entry|
        next unless shortcut_entry.is_a?(Array) && shortcut_entry.size >= 2

        sc_id, sc_opts = shortcut_entry
        next unless sc_id.to_s == id.to_s && sc_opts.is_a?(Hash)

        trigger = sc_opts['trigger_description']
        if trigger && @bind_status_labels[id]
          @bind_status_labels[id].label = trigger.to_s
        end
      end
    end

    # Refresh ALL status labels from ListShortcuts results (used on startup).
    def refresh_bind_status_labels(listed_shortcuts)
      return unless listed_shortcuts.is_a?(Array)

      listed_shortcuts.each do |shortcut_entry|
        next unless shortcut_entry.is_a?(Array) && shortcut_entry.size >= 2

        sc_id, sc_opts = shortcut_entry
        next unless sc_opts.is_a?(Hash)

        trigger = sc_opts['trigger_description']
        if trigger && @bind_status_labels[sc_id.to_s]
          @bind_status_labels[sc_id.to_s].label = trigger.to_s
        end
      end
    end

    def update_counts(val)
      @counts = [val, 0].max
      @counts_entry.text = @counts.to_s
    end

    def load_selected_profile
      idx = @profile_combo.active
      return unless idx >= 0 && idx < @cfg.profiles.size

      p = @cfg.profiles[idx]
      update_counts(p[:counts])
      @profile_name_entry.text = p[:name]
    end

    def save_profile
      name = @profile_name_entry.text
      return if name.empty?

      @cfg.save_profile(name, @counts)

      @profile_combo.remove_all
      @cfg.profiles.each { |p| @profile_combo.append_text(p[:name]) }

      idx = @cfg.profiles.index { |p| p[:name] == name }
      @profile_combo.active = idx if idx
    end

    def show_dialog(title, msg)
        dialog = Gtk::Window.new
        dialog.title = 'Radian'
        dialog.set_default_size(380, 160)
        dialog.set_resizable(false)
        dialog.modal = true
        dialog.transient_for = @win

        box = Gtk::Box.new(:vertical, 12)
        box.margin_top    = 20
        box.margin_bottom = 20
        box.margin_start  = 20
        box.margin_end    = 20

        title_lbl = Gtk::Label.new(title)
        title_lbl.add_css_class('section-title')
        title_lbl.halign = :start

        msg_lbl = Gtk::Label.new(msg)
        msg_lbl.wrap   = true
        msg_lbl.halign = :start

        ok_btn = Gtk::Button.new(label: 'OK')
        ok_btn.add_css_class('accent-btn')
        ok_btn.halign = :end
        ok_btn.signal_connect('clicked') { dialog.destroy }

        box.append(title_lbl)
        box.append(msg_lbl)
        box.append(ok_btn)

        dialog.child = box
        dialog.present
    end
  end
end
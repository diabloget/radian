# frozen_string_literal: true

module Radian
  # Thin wrapper that maps high-level actions to PortalInput calls.
  # Keeps the portal detail out of the UI layer.
  class VirtualMouse
    def initialize(portal)
      @portal = portal
    end

    def do_360(counts)
      @portal.move_mouse(counts)
    end

    def cancel
      @portal.cancel_movement
    end
  end
end
-- conf.lua
-- LOVE 2D configuration.
--
-- The game is LANDSCAPE and must re-flow to any device resolution. On desktop
-- we open a fixed landscape window (800x600) for previewing; on mobile LOVE
-- ignores this size and fills the device screen, and love.resize() re-runs each
-- state's layout so everything reflows. 800x600 stays the DESKTOP DEFAULT only —
-- no layout code may depend on those numbers (all read getWidth()/getHeight()).
--
-- TODO(packaging): hard landscape lock on Android/iOS is a manifest step, not a
-- conf.lua field in LOVE 11.5 (there is no t.window.orientation). Set the
-- orientation in AndroidManifest.xml / Info.plist when packaging the mobile build.

function love.conf(t)
    t.identity              = 'CoinFlipper'
    t.version               = '11.5'
    t.window.title          = 'Coin Flipper'
    t.window.width          = 800   -- desktop preview default (landscape); mobile fills the screen
    t.window.height         = 600
    t.window.resizable      = true  -- lets the window (and every state's layout) re-flow on resize
    t.window.highdpi        = false -- keep touch + draw coordinates in one coordinate space
    t.window.vsync          = 1
    t.console               = false
end

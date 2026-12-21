-- ~/.config/hypr/local.lua for the Parallels VM (vm/bootstrap.sh installs it).
-- The virtual display's preferred mode is 1024x768, which scale "auto" doubles
-- to a 512x384 desktop. 2560x1600 at 1.333x gives a 1920x1200 desktop: small,
-- dense UI with room around the windows (the owner found 1.6, a 1600x1000
-- desktop, too big; 1.25 gives 2048x1280 if this still is).
hl.monitor({ output = "Virtual-1", mode = "2560x1600@60", position = "0x0", scale = 1.333333 })

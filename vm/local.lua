-- ~/.config/hypr/local.lua for the Parallels VM (vm/bootstrap.sh installs it).
-- The virtual display's preferred mode is 1024x768, which scale "auto" doubles
-- to a 512x384 desktop; 2560x1600 at 2x gives 1280x800, a Retina-sized window.
hl.monitor({ output = "Virtual-1", mode = "2560x1600@60", position = "0x0", scale = 2 })

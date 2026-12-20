-- ~/.config/hypr/local.lua for the Parallels VM (vm/bootstrap.sh installs it).
-- The virtual display's preferred mode is 1024x768, which scale "auto" doubles
-- to a 512x384 desktop. 2560x1600 at 1.6x gives a 1600x1000 desktop: small,
-- dense UI (the owner's preference); 2 gives 1280x800 if that's too small.
hl.monitor({ output = "Virtual-1", mode = "2560x1600@60", position = "0x0", scale = 1.6 })

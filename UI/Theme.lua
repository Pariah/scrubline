-- Scrubline's look: the Ledger theme from Xlibris in its own accent, aqua #5FD3C8 (set in the TOC), used only on the
-- logo, section numbers, focus and the current choice. Media/ holds its own icons and logo (drawn by _dev/raster.py).
local ADDON, S = ...

local T = Xlibris.Theme(ADDON)
S.Theme = T
S.W = Xlibris.Widgets(T, "Scrubline")

T.CHAT_FONT = "Fonts\\ARIALN.TTF" -- the game's chat font, for the before / after samples
T.C.sample = { 0, 0, 0, 0.32 }
T.C.sampleBorder = { 1, 1, 1, 0.05 }

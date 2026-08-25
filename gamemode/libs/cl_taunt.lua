--[[
    Bear vs. Victims - Taunt System (client)
    Detects F4 key press and asks the server to play a taunt.
]]

if BearTaunt_CL_Loaded then return end
BearTaunt_CL_Loaded = true

local lastSent = 0

hook.Add("PlayerButtonDown", "BearTaunt_F4", function(ply, key)
    if key ~= KEY_F4 then return end
    if ply ~= LocalPlayer() then return end
    if CurTime() - lastSent < 1 then return end  -- client-side debounce
    lastSent = CurTime()

    net.Start("BearTaunt")
    net.SendToServer()
end)

local addonName, ns = ...
function ns.OnBossKilled(encounterID, encounterName, difficultyID, groupSize, success)
    if success ~= 1 then return end
    ns.InitDB()
    local boss = encounterName or ("Boss #" .. tostring(encounterID))
    local inst = GetInstanceInfo() or "Dungeon"
    local key = inst .. ":" .. boss
    local firstKill = not RedBookDB.killedBosses[key]
    RedBookDB.killedBosses[key] = (RedBookDB.killedBosses[key] or 0) + 1
    local tag = firstKill and "FIRST KILL! " or ""
    ns.AddEntry("Boss Kill", tag .. "Defeated " .. boss .. " in " .. inst .. " (" .. tostring(groupSize) .. "-player).", firstKill, true)
end
